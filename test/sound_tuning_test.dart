import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/audio_output_service.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/audio/sound_tuning.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/widgets/sound_tuning_screen.dart';
import 'package:skift_app/features/deck/widgets/tuning_response.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const headphones = AudioOutputDevice(
  id: 3,
  name: 'My headphones',
  kind: AudioOutputDeviceKind.bluetooth,
  presetKey: 'bt:demo',
  isActive: true,
);

class _Output extends AudioOutputNotifier {
  _Output() : super(enablePlatformBridge: false) {
    state = const AudioOutputState(
      isSupported: true,
      devices: [headphones],
      activeDeviceId: 3,
    );
  }
  void unplug() => state = const AudioOutputState(isSupported: true);
}

class _Playing extends SkiftAudioController {
  _Playing()
      : super(
          readConfig: SkiftAppConfig.initial,
          readFx: AudioFxState.new,
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          autoHydrateLastPlayed: false,
        ) {
    state = const PlaybackState(
      currentTrack: MediaTrack(
        id: 'demo',
        title: 'Test song',
        artist: 'Test artist',
        provider: TrackProvider.local,
        localFilePath: 'test.mp3',
      ),
      isPlaying: true,
    );
  }

  void start() => state = state.copyWith(isPlaying: true, isBuffering: false);
  @override
  Future<void> applySoundLabFx(AudioFxState fx) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('com.skift.app/sound_lab_presets');
  const dsp = MethodChannel(SkiftSoundLabDsp.channelName);
  final calls = <MethodCall>[];
  late _Output output;
  late ProviderContainer c;
  bool clip = false;
  setUp(() {
    TestWidgetsFlutterBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    clip = false;
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(dsp, (call) async {
      if (call.method != 'getLabFrame') return null;
      return <String, dynamic>{
        'spectrum': Float64List.fromList(List.filled(48, .5)),
        'overFullScale': clip,
        'overload': true,
        'gr': 2.0,
        'preview': false,
        'response': Float64List(1029)
          ..[1024] = 48000
          ..[1025] = 48000,
      };
    });
    output = _Output();
    c = ProviderContainer(
      overrides: [
        audioControllerProvider.overrideWith((_) => _Playing()),
        audioOutputProvider.overrideWith((_) => output),
      ],
    );
  });
  tearDown(() {
    c.dispose();
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(dsp, null);
  });

  test('all goals preserve base and match energy in both orders', () {
    final fx = AudioFxState(eqBands: const [2, 1, 0, 0, 0, 0, 0, 0, 0, 0]);
    final reference = TuningReference(
      fx,
      spectrum: List.generate(48, (i) => i < 15 ? .85 : .15),
    );
    expect(reference.sampled, isTrue);
    for (final goal in TuningGoal.values) {
      final a = reference.compare(goal, 0, 1, flip: false);
      final b = reference.compare(goal, 0, 1, flip: true);
      expect(a.matched, isTrue, reason: '$goal ${a.differenceDb}');
      expect(b.strengths, [1, 0]);
      expect(
        b.options.first.fx.preampDb,
        closeTo(a.options.last.fx.preampDb, .001),
      );
      for (final option in a.options) {
        expect(option.headroom, greaterThan(.9));
        expect(option.fx.preampDb, lessThanOrEqualTo(0));
      }
    }
    expect(fx.eqBands.first, 2);
    expect(fx.preampDb, 0);
    expect(fx.stereoWidth, 1);
  });

  test('sampled bass-heavy material changes matching and silence falls back',
      () {
    final fx = AudioFxState();
    final flat = TuningReference(fx, spectrum: List.filled(48, 0));
    final bass = TuningReference(
      fx,
      spectrum: List.generate(48, (i) => i < 12 ? .9 : .05),
    );
    expect(flat.sampled, isFalse);
    final x = flat.compare(TuningGoal.bass, 0, 1, flip: false);
    final y = bass.compare(TuningGoal.bass, 0, 1, flip: false);
    expect(y.matched, isTrue);
    expect(
      (x.options.first.fx.preampDb - y.options.first.fx.preampDb).abs(),
      greaterThan(.5),
    );
  });

  test('graphic designs support every layout and protect manual attenuation',
      () {
    for (final n in [5, 10, 15, 31]) {
      final fx = AudioFxState(
        graphicBandCount: n,
        graphicBands: List.filled(n, 0),
        preampDb: -9,
      );
      final ref = TuningReference(fx);
      final tuned = ref.compensate(TuningGoal.soft.tune(fx, 1));
      expect(tuned.fx.activeGraphicGains, hasLength(n));
      expect(tuned.fx.activeGraphicGains.last, lessThan(0));
      expect(tuned.fx.preampDb, lessThanOrEqualTo(-9));
    }
    expect(TuningGoal.natural.unavailable(AudioFxState()), isNotNull);
    expect(
      TuningGoal.space.unavailable(AudioFxState(monoDownmix: true)),
      isNotNull,
    );
  });

  test(
      'parametric tuning preserves side-specific bands and rejects unsafe peaks',
      () {
    const narrow = ParametricEqBand(
      id: 'right',
      freqHz: 2763,
      gainDb: 33,
      q: 12,
      channel: EqChannel.right,
    );
    final fx = AudioFxState(
      eqMode: EqMode.parametric,
      parametricBands: const [narrow],
    );
    final tuned = TuningGoal.vocals.tune(fx, 1);
    expect(tuned.parametricBands, hasLength(3));
    expect(tuned.parametricBands.first, same(narrow));
    final ref = TuningReference(fx);
    expect(ref.compensate(tuned).risk, isTrue);
    expect(ref.compare(TuningGoal.vocals, 0, 1, flip: false).matched, isFalse);
    final full = fx.copyWith(parametricBands: List.filled(64, narrow));
    expect(TuningGoal.bass.unavailable(full), isNotNull);
  });

  test('preview leaves settings alone and cancellation restores the draft',
      () async {
    final studio = c.read(audioFxProvider.notifier);
    await studio.presetsReady;
    final original = c.read(audioFxProvider);
    final changed = TuningGoal.bass.tune(original, 1);
    expect(await studio.previewTuning(changed), isTrue);
    expect(c.read(audioFxProvider), same(original));
    studio.cancelTuning();
    expect(
      calls.map((e) => e.method),
      containsAllInOrder(['preview', 'cancelPreview']),
    );
    expect(c.read(audioFxProvider).savedPresets, isEmpty);
  });

  test(
      'preset and width assignment survive restart and duplicate names are protected',
      () async {
    final studio = c.read(audioFxProvider.notifier);
    await studio.presetsReady;
    final original = c.read(audioFxProvider);
    final tuned = TuningReference(original)
        .compensate(TuningGoal.space.tune(original, 1))
        .fx;
    await studio.saveTuning(tuned, 'Stage', device: headphones);
    final fx = c.read(audioFxProvider);
    expect(fx.activeSavedPreset?.name, 'Stage');
    expect(fx.deviceAssignments['bt:demo']?.stereoWidth, closeTo(1.28, .001));
    await expectLater(studio.saveTuning(tuned, ' stage '), throwsArgumentError);
    final second = ProviderContainer(
      overrides: [
        audioControllerProvider.overrideWith((_) => _Playing()),
        audioOutputProvider.overrideWith((_) => _Output()),
      ],
    );
    addTearDown(second.dispose);
    final restored = second.read(audioFxProvider.notifier);
    await restored.presetsReady;
    expect(second.read(audioFxProvider).savedPresets.single.name, 'Stage');
    expect(restored.applyDeviceAssignmentIfMatched(headphones), isTrue);
    expect(second.read(audioFxProvider).stereoWidth, closeTo(1.28, .001));
    await restored.resetTuning();
    final reset = second.read(audioFxProvider);
    expect(reset.stereoWidth, original.stereoWidth);
    expect(reset.deviceAssignments, isEmpty);
    expect(restored.hasManualEdits, isFalse);
    expect(restored.applyDeviceAssignmentIfMatched(headphones), isTrue);
    expect(second.read(audioFxProvider).stereoWidth, original.stereoWidth);
    expect(reset.savedPresets.single.name, 'Stage');
    expect(reset.activeSavedPreset, isNull);
    output.unplug();
    await expectLater(
      studio.saveTuning(tuned, 'Test', device: headphones),
      throwsStateError,
    );
  });

  test('unsafe gain cannot be saved over the current EQ', () async {
    final studio = c.read(audioFxProvider.notifier);
    await studio.presetsReady;
    final original = c.read(audioFxProvider);
    await expectLater(
      studio.saveTuning(original.copyWith(preampDb: 12), 'Unsafe'),
      throwsStateError,
    );
    expect(c.read(audioFxProvider), same(original));
  });

  test('reset restores the prior EQ and replaced device rule', () async {
    final studio = c.read(audioFxProvider.notifier);
    await studio.presetsReady;
    studio.setEqBand(3, 2);
    studio.setPreampDb(-6);
    await studio.assignCurrentEqToDevice(headphones, presetName: 'Original');
    final original = c.read(audioFxProvider);
    final tuned = TuningReference(original)
        .compensate(TuningGoal.bass.tune(original, 1))
        .fx;
    await studio.saveTuning(tuned, 'Bass', device: headphones);
    await studio.resetTuning();
    final fx = c.read(audioFxProvider);
    expect(fx.activeGraphicGains, original.activeGraphicGains);
    expect(fx.preampDb, -6);
    expect(fx.deviceAssignments['bt:demo']?.presetName, 'Original');
    expect(TuningCurve.measure(fx).risk, isFalse);
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => SoundTuningScreen.show(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    (c.read(audioControllerProvider.notifier) as _Playing).start();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final target = find.byKey(Key(key));
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('dark tabs have contrast and flat reset needs confirmation',
      (tester) async {
    await open(tester);
    for (final label in ['Simple', 'Studio']) {
      await tester.tap(find.text(label));
      await tester.pump(const Duration(milliseconds: 300));
      final tabs = tester.widget<SegmentedButton<bool>>(
        find.byType(SegmentedButton<bool>),
      );
      final selected = {WidgetState.selected};
      final bg = tabs.style!.backgroundColor!.resolve(selected)!;
      final fg = tabs.style!.foregroundColor!.resolve(selected)!;
      final a = bg.computeLuminance() + .05;
      final b = fg.computeLuminance() + .05;
      expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
    }
    c.read(audioFxProvider.notifier).setEqBand(2, 6);
    await tap(tester, 'reset_tuning');
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.read(audioFxProvider).eqBands[2], 6);
    await tester.tap(find.text('Reset'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.read(audioFxProvider).activeGraphicGains, everyElement(0));
    expect(c.read(audioFxProvider).limiterEnabled, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'blind listening switches after six seconds and cancels on route change',
      (tester) async {
    await open(tester);
    expect(
      find.text('Limiter engaged'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((e) => e.data)
          .join(' '),
    );
    clip = true;
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    expect(find.text('Clipping risk detected'), findsOneWidget);
    await tap(tester, 'start_tuning');
    expect(find.text('A'), findsOneWidget);
    expect(find.text('Original'), findsNothing);
    expect(find.byType(TuningResponseChart), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 2));
    expect(calls.where((e) => e.method == 'preview'), hasLength(2));
    await tap(tester, 'tuning_prefer');
    expect(find.textContaining('Round 2'), findsOneWidget);
    output.unplug();
    await tester.pump();
    expect(calls.last.method, 'cancelPreview');
    expect(c.read(audioFxProvider).savedPresets, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('both listening rounds lead to a saved preferred sound',
      (tester) async {
    await open(tester);
    await tap(tester, 'tuning_blind');
    await tap(tester, 'start_tuning');
    for (var round = 1; round <= 2; round++) {
      expect(find.textContaining('Round $round'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 2));
      await tap(tester, 'tuning_prefer');
    }
    expect(find.byType(TuningResponseChart), findsOneWidget);
    expect(c.read(audioFxProvider).savedPresets, isEmpty);
    await tap(tester, 'save_tuning');
    await tester.pump(const Duration(milliseconds: 600));
    final saved = c.read(audioFxProvider).savedPresets.single;
    expect(saved.eqBands.first, greaterThan(3.5));
    expect(
      TuningCurve.measure(c.read(audioFxProvider)).peakDb,
      greaterThan(4.0),
    );
    expect(saved.preampDb, lessThan(-1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('31-band parallel EQ stays accurate and avoids treble phase collapse',
      () {
    final flat31 = AudioFxState(
      graphicBandCount: 31,
      graphicBands: List.filled(31, 0.0),
    );
    final bass31 = TuningGoal.bass.tune(flat31, 1.0);
    final bassCurve = TuningCurve.measure(
      bass31.copyWith(preampDb: -6, autoPreamp: false),
    );
    // Target is +3.0 dB below 135 Hz; parallel solver prevents +5..+7 dB bloat.
    expect(bassCurve.peakDb, inInclusiveRange(2.5, 3.4));

    final centers31 = flat31.graphicCenters;
    final cutUser = flat31.copyWith(
      graphicBands: [
        for (final hz in centers31) hz >= 5000 ? -4.0 : 0.0,
      ],
    );
    final beforeCut = TuningCurve.measure(
      cutUser.copyWith(preampDb: -6, autoPreamp: false),
    );
    final softCut = TuningGoal.soft.tune(cutUser, 1.5);
    final afterCut = TuningCurve.measure(
      softCut.copyWith(preampDb: -6, autoPreamp: false),
    );
    final worstDrop = afterCut.shape.reduce((a, b) => a < b ? a : b);
    final beforeMin = beforeCut.shape.reduce((a, b) => a < b ? a : b);
    // Avoids the old -17 dB comb-filter black hole on stacked 31-band cuts.
    expect(worstDrop, greaterThan(beforeMin - 6.0));
  });

  test('non-DVC headroom avoids double-cut and post-EQ stages prevent clipping',
      () {
    final userEq = AudioFxState(
      eqBands: const [5, 4, 2, 0, 0, 0, 1, 3, 4, 3],
      centerFocusDb: 3.0,
      compMix: 0.5,
      compMakeupDb: 6.0,
      filterType: SweepFilterType.lowpass,
      filterCutoffNorm: 0.65,
      filterResonanceQ: 4.0,
    );
    const nonDvc = TuningDspContext(dvcActive: false, volumeBoost: 1.25);
    const withDvc = TuningDspContext(dvcActive: true);

    final refNonDvc = TuningReference(userEq, dsp: nonDvc);
    final refDvc = TuningReference(userEq, dsp: withDvc);
    final tuned = TuningGoal.bass.tune(userEq, 1.0);
    final compNonDvc = refNonDvc.compensate(tuned);
    final compDvc = refDvc.compensate(tuned);

    expect(compNonDvc.risk, isFalse);
    expect(compDvc.risk, isFalse);
    expect(compNonDvc.headroom, greaterThanOrEqualTo(1.4));
    expect(compDvc.headroom, greaterThanOrEqualTo(1.4));
    // Non-DVC already applies -6 dB in native C++; preampDb must not double-cut
    // by the full 6 dB (even accounting for 1.25x ~1.94 dB volumeBoost).
    expect(compNonDvc.fx.preampDb, greaterThan(compDvc.fx.preampDb + 2.5));

    // Verify centerFocusDb + compMakeupDb + sweep resonance are included in peak.
    final plainCurve = TuningCurve.measure(
      AudioFxState(eqBands: const [5, 4, 2, 0, 0, 0, 1, 3, 4, 3]),
      dsp: withDvc,
    );
    final loadedCurve = TuningCurve.measure(userEq, dsp: withDvc);
    expect(loadedCurve.peakDb, greaterThan(plainCurve.peakDb + 8.0));
  });

  testWidgets('stale pre-tuning clipping warning clears when tuning starts',
      (tester) async {
    await open(tester);
    clip = true;
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    expect(find.text('Clipping risk detected'), findsOneWidget);
    // Once tuning starts with compensated preview, stale pre-tuning clip clears.
    clip = false;
    await tap(tester, 'start_tuning');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Clipping risk detected'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Studio shows the calculated curve and saves an assigned preset',
      (tester) async {
    await open(tester);
    await tester.tap(find.text('Studio'));
    await tester.pump();
    await tap(tester, 'preview_curve');
    expect(find.byType(TuningResponseChart), findsOneWidget);
    expect(find.byKey(const Key('tuning_strength')), findsOneWidget);
    await tap(tester, 'save_tuning');
    await tester.pump(const Duration(milliseconds: 600));
    expect(c.read(audioFxProvider).savedPresets.single.name, 'Stronger bass');
    expect(c.read(audioFxProvider).deviceAssignments['bt:demo'], isNotNull);
    expect(find.text('Open'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
