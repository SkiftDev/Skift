import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/audio_output_service.dart';
import 'package:skift_app/core/audio/autoeq_catalog_service.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/audio/skift_eq_codec.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('HD 650 AutoEQ correction retains all measured centers in file order',
      () {
    final input = File('test/fixtures/eq/hd650.txt').readAsStringSync();
    final entry = AutoEqCatalogService.buildEntryFromRawParametric(input)!;
    expect(entry.preamp, -6.1);
    expect(
      entry.filters.map((f) => f.freq),
      [105, 8800, 118, 37, 3169, 10000, 1227, 2055, 587, 5332],
    );
    expect(entry.filters.last.q, 5.75);
    expect(entry.filters[5].type, 'HSC');
  });
  String fixture(String name) =>
      File('test/fixtures/eq/$name').readAsStringSync();
  test(
      'APO corner shelves, default Q, channel scopes, comments and disabled bands',
      () {
    final raw = fixture('channels.txt');
    final p = SkiftEqCodec.parseAny(raw).single;
    expect(p.originalApo, raw);
    final b = p.parametricBands;
    expect(b, hasLength(13));
    expect(p.preampDb, -5.375);
    expect(b.first.channel, EqChannel.left);
    expect(b[1].enabled, false);
    expect(b[1].freqHz, 1000.25);
    expect(b[2].channel, EqChannel.right);
    expect(b[5].channel, EqChannel.stereo);
    expect(b[5].q, closeTo(math.sqrt(.5), 1e-12));
    expect(b.first.freqHz, closeTo(158.48931924611136, 1e-10));
    expect(
      b.first.q,
      closeTo(
        1 / math.sqrt(math.pow(10, .2) + math.pow(10, -.2) + 2),
        1e-12,
      ),
    );
    expect(b[2].freqHz, closeTo(7943.282347242815, 1e-9));
    expect(b[10].type, ParametricFilterType.notch);
    expect(b[10].q, 30);
    final out = SkiftEqCodec.exportEqualizerApoTxt(
      AudioFxState(
        autoPreamp: false,
        preampDb: p.preampDb,
        eqMode: p.eqMode,
        parametricBands: b,
      ),
      presetName: p.name,
    );
    expect(out, contains('Channel: R'));
    expect(out, contains('Channel: all'));
    expect(out, contains('OFF PK'));
    final copy = SkiftEqCodec.parseAny(out).single;
    expect(
      copy.parametricBands.map((f) => f.toJson()),
      b.map((f) => f.toJson()),
    );
    expect(copy.preampDb, p.preampDb);
  });

  test(
      'Skift EQ object and array, real graphic zero Q, tone, channels and extension fields',
      () {
    final raw = fixture('eq_preset.json');
    final presets = SkiftEqCodec.parseAny(raw);
    expect(presets, hasLength(2));
    final p = presets.first;
    expect(p.trebleGainDb, 1.125);
    expect(p.parametricBands, hasLength(3));
    expect(p.parametricBands.first.gainDb, -6.799999713897705);
    expect(
      p.parametricBands.map((b) => b.channel),
      EqChannel.values.skip(1).followedBy([EqChannel.stereo]),
    );
    expect(p.parametricBands.last.enabled, false);
    expect(presets.last.eqMode, EqMode.graphic);
    expect(presets.last.graphicBands, hasLength(10));
    expect(presets.last.preampDb, -12);
    expect(jsonDecode(SkiftEqCodec.exportPresets(presets)), jsonDecode(raw));
    final obj = jsonDecode(raw)[0];
    final parsed = SkiftEqCodec.parseAny(jsonEncode(obj));
    expect(jsonDecode(SkiftEqCodec.exportPresets(parsed)), obj);
    final fresh = SkiftEqCodec.exportPresetJson(
      AudioFxState(eqMode: p.eqMode, parametricBands: p.parametricBands),
      presetName: 'User',
      single: true,
    );
    final copy = SkiftEqCodec.parseAny(fresh).single;
    expect(
      copy.parametricBands.map((b) => b.toJson()),
      p.parametricBands.map((b) => b.toJson()),
    );
  });

  test(
      'Saved imports keep source fields and comments, edits export current values',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctrl = container.read(audioFxProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    AudioFxState fx() => container.read(audioFxProvider);
    for (final preset in SkiftEqCodec.parseAny(fixture('eq_preset.json'))) {
      await ctrl.applyImportedPreset(preset);
      final stored = CustomFxPreset.fromJson(fx().savedPresets.first.toJson());
      expect(stored.presetSource, preset.source);
      final wire =
          SkiftEqCodec.exportPresetJson(fx(), presetName: preset.name);
      expect(jsonDecode(wire), [preset.originalJson]);
      ctrl.setPreampDb(-7.125);
      expect(
        SkiftEqCodec.parseAny(
          SkiftEqCodec.exportPresetJson(
            fx(),
            presetName: preset.name,
          ),
        ).single.preampDb,
        -7.125,
      );
    }
    final raw = fixture('channels.txt');
    final apo = SkiftEqCodec.parseAny(raw).single;
    await ctrl.applyImportedPreset(apo);
    expect(
      SkiftEqCodec.exportEqualizerApoTxt(fx(), presetName: apo.name),
      raw,
    );
  });

  test(
      'Reject incomplete, invalid, ambiguous and over-capacity presets atomically',
      () {
    for (final text in [
      '{',
      '[]',
      '{}',
      '{"bands":[null]}',
      '{"parametric":true,"bands":[{"frequency":1,"gain":3}]}',
      '{"parametric":true,"bands":[{"frequency":55,"gain":3,"channels":17}]}',
      'Channel: surround\nFilter 1: ON LP Fc 2000 Hz',
      'Preamp: -4 dB\nFilter 1: ON PK Fc 100 Hz Gain -1 dB',
      'Filter 1: OFF NO Fc 0 Hz',
      'Filter 1: ON HS 0 dB Fc 90 Hz Gain 4 dB',
      'Filter 1: ON XYZ Fc 155 Hz Q 2',
      'Filter 1: ON HPQ Fc 200 Hz Q -1',
      List.filled(65, 'Filter: ON LP Fc 212 Hz').join('\n'),
    ]) {
      expect(SkiftEqCodec.parseAny(text), isEmpty, reason: text);
    }
  });

  test(
      'AutoEQ map keeps both 64-band slots, independent preamps, tone, disabled and routed bands',
      () {
    final raw = [
      'Preamp: -6.125 dB',
      'Channel: R',
      for (var i = 0; i < 64; i++)
        'Filter $i: ${i == 63 ? 'OFF' : 'ON'} PK Fc ${100 + i} Hz Gain 1 dB Q 1.25',
    ].join('\n');
    final profile = AutoEqCatalogService.buildEntryFromRawParametric(raw)!;
    final stored = AutoEqEntry.fromJson(
      jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>,
    );
    final fx = AudioFxState(
      eqMode: EqMode.parametric,
      autoPreamp: false,
      preampDb: -3.75,
      bassGainDb: 2.0,
      selectedAutoEq: stored,
      parametricBands: [
        for (var i = 0; i < 64; i++)
          ParametricEqBand(
            id: 'u$i',
            freqHz: 1000 + i.toDouble(),
            gainDb: -.125,
          ),
      ],
    );
    final map = SkiftSoundLabDsp.serializeParams(fx, isLiveTrack: false);
    expect(map['parametricBands'], hasLength(64));
    expect(map['autoEqFilters'], hasLength(64));
    expect(map['autoEqFilters'].last['enabled'], false);
    expect(map['autoEqFilters'].first['channel'], 'right');
    expect(map['autoEqPreampDb'], -6.125);
    expect(map['preampDb'], -3.75);
    expect(map['bassGainDb'], 2);
    final disabled = SkiftSoundLabDsp.serializeParams(
      fx.copyWith(autoEqEnabled: false),
      isLiveTrack: false,
    );
    expect(disabled['autoEqPreampDb'], 0);
    expect(disabled['autoEqFilters'], isEmpty);
    expect(disabled['parametricBands'], map['parametricBands']);
  });

  test(
      'Offline discovery, preview rollback, apply, independent toggle and explicit clone',
      () async {
    final service = AutoEqCatalogService();
    final found = await service.searchCatalog('Sony WH-1000XM5', limit: 3);
    final profile =
        (await service.resolveProfile(found.items.first, offlineMode: true))
            .entry!;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctrl = container.read(audioFxProvider.notifier);
    AudioFxState fx() => container.read(audioFxProvider);
    await Future<void>.delayed(Duration.zero);
    ctrl.setPreampDb(-2);
    ctrl.setBassGainDb(3);
    final before = fx();
    ctrl.previewAutoEq(profile);
    expect(ctrl.autoEqPreview, profile);
    expect(fx().selectedAutoEq, isNull);
    ctrl.cancelAutoEqPreview();
    expect(ctrl.autoEqPreview, isNull);
    expect(fx(), same(before));
    ctrl.previewAutoEq(profile);
    ctrl.applyAutoEqPreview();
    expect(fx().activeAutoEq, profile);
    expect(fx().parametricBands, before.parametricBands);
    expect(fx().bassGainDb, 3);
    expect(fx().preampDb, -2);
    ctrl.setAutoEqEnabled(false);
    expect(fx().activeAutoEq, isNull);
    expect(fx().selectedAutoEq, profile);
    ctrl.setAutoEqEnabled(true);
    ctrl.cloneAutoEqToUserBands();
    expect(fx().activeAutoEq, isNull);
    expect(
      fx().parametricBands,
      hasLength(profile.filters.isEmpty ? 10 : profile.filters.length),
    );
    expect(fx().preampDb, profile.preamp);
    expect(fx().bassGainDb, 3);
  });

  test(
      'Unsaved tuning stays pinned across route changes until explicit save or resume',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctrl = container.read(audioFxProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    const usb = AudioOutputDevice(
      id: 91,
      name: 'DAC',
      kind: AudioOutputDeviceKind.usb,
      presetKey: 'usb:12:34',
    );
    ctrl.setPreampDb(-1);
    await ctrl.saveGlobalDefault();
    ctrl.setPreampDb(-2);
    await ctrl.assignCurrentEqToOutputType(AudioOutputDeviceKind.usb);
    ctrl.setPreampDb(-3);
    await ctrl.assignCurrentEqToDevice(usb);
    ctrl.setPreampDb(-4);
    await ctrl.assignCurrentEqToSong('track');
    ctrl.setPreampDb(-5);
    expect(ctrl.hasManualEdits, true);
    expect(ctrl.applyDeviceAssignmentIfMatched(usb), false);
    expect(container.read(audioFxProvider).preampDb, -5);
    await ctrl.resumeAutoAssignment();
    expect(ctrl.applyDeviceAssignmentIfMatched(usb), true);
    expect(container.read(audioFxProvider).preampDb, -3);
    await ctrl.removeDeviceAssignment('usb:12:34');
    ctrl.applyDeviceAssignmentIfMatched(usb);
    expect(container.read(audioFxProvider).preampDb, -2);
    await ctrl.removeDeviceAssignment('usb');
    ctrl.applyDeviceAssignmentIfMatched(usb);
    expect(container.read(audioFxProvider).preampDb, -1);
  });

  test(
      'Saved presets preserve Bass, Treble, Tone toggle, ±15 dB bands, Lab options, and AutoEQ',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctrl = container.read(audioFxProvider.notifier);
    AudioFxState fx() => container.read(audioFxProvider);
    await Future<void>.delayed(Duration.zero);

    ctrl.setEqBand(0, 14.5);
    ctrl.setEqBand(9, -14.0);
    ctrl.setToneEnabled(true);
    ctrl.setBassGainDb(11.5);
    ctrl.setBassFreqHz(75.0);
    ctrl.setBassQ(1.1);
    ctrl.setTrebleGainDb(8.0);
    ctrl.setTrebleFreqHz(11500.0);
    ctrl.setTrebleQ(0.75);
    ctrl.setLimiterEnabled(false);
    ctrl.setLabOptions(
      fx().lab.copyWith(dvcEnabled: false, noDvcHeadroomDb: -4.0),
    );
    await ctrl.saveCustomPreset('Heavy Bass Q45');
    final savedA = fx().savedPresets.first;
    expect(fx().isEqCustom, isFalse);
    expect(fx().activeSavedPresetId, savedA.id);

    // Tweak Bass -> must mark custom & clear active saved preset
    ctrl.setBassGainDb(2.0);
    expect(fx().isEqCustom, isTrue);
    expect(fx().activeSavedPresetId, isNull);

    // Save second preset with Tone OFF and EQ OFF
    ctrl.setToneEnabled(false);
    ctrl.setEqEnabled(false);
    await ctrl.saveCustomPreset('Bypassed Tone');

    // Reload preset A from JSON round-trip and apply it
    final reloadedA = CustomFxPreset.fromJson(
      jsonDecode(jsonEncode(savedA.toJson())) as Map<String, dynamic>,
    );
    ctrl.applyCustomPreset(reloadedA);
    expect(fx().eqEnabled, isTrue);
    expect(fx().toneEnabled, isTrue);
    expect(fx().eqBands[0], closeTo(14.5, 0.01));
    expect(fx().eqBands[9], closeTo(-14.0, 0.01));
    expect(fx().bassGainDb, closeTo(11.5, 0.01));
    expect(fx().bassFreqHz, closeTo(75.0, 0.01));
    expect(fx().bassQ, closeTo(1.1, 0.01));
    expect(fx().trebleGainDb, closeTo(8.0, 0.01));
    expect(fx().trebleFreqHz, closeTo(11500.0, 0.01));
    expect(fx().trebleQ, closeTo(0.75, 0.01));
    expect(fx().limiterEnabled, isFalse);
    expect(fx().lab.dvcEnabled, isFalse);
    expect(fx().lab.noDvcHeadroomDb, closeTo(-4.0, 0.01));

    // Switch to second preset -> Tone OFF & EQ OFF restored
    final savedB =
        fx().savedPresets.firstWhere((p) => p.name == 'Bypassed Tone');
    ctrl.applyCustomPreset(savedB);
    expect(fx().toneEnabled, isFalse);
    expect(fx().eqEnabled, isFalse);
  });

  test(
      'Single preset JSON round-trips 31-band 16 Hz, Bass/Treble, Tone, Limiter, and Lab options',
      () async {
    final fx = AudioFxState(
      eqMode: EqMode.graphic,
      eqEnabled: true,
      toneEnabled: false,
      graphicBandCount: 31,
      graphicBands: List<double>.generate(31, (i) => i == 0 ? 9.5 : 0.0),
      preampDb: -3.5,
      autoPreamp: false,
      limiterEnabled: true,
      limiterThresholdDb: -1.5,
      bassGainDb: 12.0,
      bassFreqHz: 80.0,
      bassQ: 0.95,
      trebleGainDb: 6.5,
      trebleFreqHz: 12000.0,
      trebleQ: 0.7,
      lab: const SoundLabOptions(
        dspBorderGain: false,
        dvcEnabled: true,
        noDvcHeadroomDb: -3.0,
        scaledLimiterThreshold: true,
      ),
      stereoExpander: 0.45,
      stereoPan: -0.2,
    );

    final exported =
        SkiftEqCodec.exportPresetJson(fx, presetName: '31B Club');
    final parsed = SkiftEqCodec.parseAny(exported);
    expect(parsed, hasLength(1));
    final p = parsed.single;
    expect(p.graphicBandCount, 31);
    expect(p.graphicBands.first, closeTo(9.5, 0.01));
    expect(p.bassGainDb, closeTo(12.0, 0.01));
    expect(p.trebleGainDb, closeTo(6.5, 0.01));
    expect(p.toneEnabled, isFalse);
    expect(p.limiterThresholdDb, closeTo(-1.5, 0.01));
    expect(p.lab?.dspBorderGain, isFalse);
    expect(p.lab?.scaledLimiterThreshold, isTrue);
    expect(p.stereoExpander, closeTo(0.45, 0.01));
    expect(p.stereoPan, closeTo(-0.2, 0.01));

    // exportPresets without originalJson must preserve Bass & Treble too
    final stripRaw = ImportedEqPreset(
      name: p.name,
      eqMode: p.eqMode,
      preampDb: p.preampDb,
      graphicBandCount: p.graphicBandCount,
      graphicBands: p.graphicBands,
      bassGainDb: p.bassGainDb,
      bassFreqHz: p.bassFreqHz,
      bassQ: p.bassQ,
      trebleGainDb: p.trebleGainDb,
      trebleFreqHz: p.trebleFreqHz,
      trebleQ: p.trebleQ,
    );
    final reExported =
        SkiftEqCodec.parseAny(SkiftEqCodec.exportPresets([stripRaw]))
            .single;
    expect(reExported.bassGainDb, closeTo(12.0, 0.01));
    expect(reExported.trebleGainDb, closeTo(6.5, 0.01));
  });

  test(
      'Full Equalizer Settings backup exports and restores active EQ, Bass/Treble, saved presets, and device rules',
      () async {
    final src = ProviderContainer();
    addTearDown(src.dispose);
    final srcCtrl = src.read(audioFxProvider.notifier);
    await Future<void>.delayed(Duration.zero);

    const q45 = AudioOutputDevice(
      id: 45,
      name: 'soundcore Space Q45',
      kind: AudioOutputDeviceKind.bluetooth,
      presetKey: 'bt:q45',
    );
    srcCtrl.setEqBand(0, 8.0);
    srcCtrl.setBassGainDb(10.5);
    srcCtrl.setTrebleGainDb(5.0);
    srcCtrl.setPreampDb(-2.5);
    srcCtrl.setLimiterThresholdDb(-0.5);
    srcCtrl.setStereoExpander(0.35);
    await srcCtrl.saveCustomPreset('Q45 Punch');
    await srcCtrl.assignCurrentEqToDevice(q45, presetName: 'Q45 Punch');
    await srcCtrl.saveGlobalDefault(presetName: 'Q45 Punch');

    final backupJson = srcCtrl.exportFullEqualizerJson();
    final parsed = SkiftEqCodec.parseFullEqualizerJson(backupJson);
    expect(parsed, isNotNull);
    expect(parsed!.savedPresets, hasLength(1));
    expect(parsed.deviceAssignments.containsKey('bt:q45'), isTrue);
    expect(parsed.globalAssignment, isNotNull);

    // Restore into a completely fresh container
    SharedPreferences.setMockInitialValues({});
    final dst = ProviderContainer();
    addTearDown(dst.dispose);
    final dstCtrl = dst.read(audioFxProvider.notifier);
    await Future<void>.delayed(Duration.zero);

    await dstCtrl.importFullEqualizerSettings(parsed, replacePresets: true);
    final restored = dst.read(audioFxProvider);
    expect(restored.eqBands[0], closeTo(8.0, 0.01));
    expect(restored.bassGainDb, closeTo(10.5, 0.01));
    expect(restored.trebleGainDb, closeTo(5.0, 0.01));
    expect(restored.preampDb, closeTo(-2.5, 0.01));
    expect(restored.limiterThresholdDb, closeTo(-0.5, 0.01));
    expect(restored.stereoExpander, closeTo(0.35, 0.01));
    expect(restored.savedPresets.map((p) => p.name), ['Q45 Punch']);
    expect(restored.deviceAssignments.containsKey('bt:q45'), isTrue);
    expect(restored.activeSavedPreset?.name, 'Q45 Punch');
  });

  test('Signature sets its own tone, kick, vocal presence and headroom',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctrl = container.read(audioFxProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    ctrl.applyEqPreset(EqPreset.bass);
    ctrl.setToneEnabled(false);
    ctrl.setPreampDb(6);
    ctrl.setLimiterEnabled(false);
    ctrl.applyEqPreset(EqPreset.signature);
    final fx = container.read(audioFxProvider);
    expect(fx.activeEqPresetLabel, 'Skift Signature');
    expect(fx.toneEnabled, isTrue);
    expect(fx.bassGainDb, 3.1);
    expect(fx.trebleGainDb, 2.6);
    expect(fx.autoPreamp, isTrue);
    expect(fx.preampDb, 0);
    expect(fx.limiterEnabled, isTrue);
    expect(fx.limiterThresholdDb, -.8);

    for (final rate in [44100.0, 48000.0, 96000.0]) {
      final curve = EqResponseMath.evaluateResponseCurve(
        fx,
        freqsHz: const [31, 62, 125, 250, 2000, 4000, 8000, 16000],
        sampleRate: rate,
        includeTone: true,
      );
      expect(curve[0], inInclusiveRange(4, 5));
      expect(curve[1], inInclusiveRange(4.5, 5.5));
      expect(curve[2], inInclusiveRange(1.5, 3));
      expect(curve[3], inInclusiveRange(-1.2, 0));
      expect(curve[4], greaterThan(curve[5]));
      expect(curve[6], inInclusiveRange(1, 2.5));
      expect(curve[7], inInclusiveRange(2, 3.5));
    }
    for (final count in GraphicEqLayouts.supportedCounts) {
      ctrl.setGraphicBandCount(count);
      ctrl.applyEqPreset(EqPreset.signature);
      final state = container.read(audioFxProvider);
      final peak = EqResponseMath.evaluateResponseCurve(
        state,
        freqsHz: EqResponseMath.logFrequencyGrid(512),
        includeTone: true,
      ).reduce(math.max);
      expect(peak + state.effectivePreampDb, closeTo(0, .15));
    }
  });

  test('Bass+ is BoomBox-exclusive, removed from EqPreset, and locks Sound Lab EQ', () async {
    expect(EqPreset.values.any((p) => p.id == 'bass_plus'), isFalse);
    expect(
      BoomBoxBassPlusProfile.gains10,
      [-2.9, 4.3, 7.8, 4.2, -2.0, 3.7, 7.6, 3.6, -1.3, 3.3],
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctrl = container.read(audioFxProvider.notifier);
    await Future<void>.delayed(Duration.zero);

    ctrl.applyEqPreset(EqPreset.rock);
    ctrl.setToneEnabled(true);
    ctrl.setBassGainDb(4.0);
    ctrl.setTrebleGainDb(2.5);
    ctrl.setBoomBoxBassPlus(true);
    final active = container.read(audioFxProvider);
    expect(active.boomBoxBassPlus, isTrue);
    expect(active.activeEqPresetLabel, 'Bass+ (BoomBox)');

    final params = SkiftSoundLabDsp.serializeParams(active, isLiveTrack: false);
    expect(params['eqEnabled'], isTrue);
    expect(params['eqBands'], BoomBoxBassPlusProfile.gains10);
    expect(params['toneEnabled'], isTrue);
    expect(params['bassGainDb'], closeTo(12.0, 0.01));
    expect(params['trebleGainDb'], closeTo(11.2, 0.01));
    expect(params['bassFreqHz'], closeTo(90.0, 0.01));
    expect(params['bassQ'], closeTo(0.8, 0.01));
    expect(params['trebleFreqHz'], closeTo(10000.0, 0.01));
    expect(params['trebleQ'], closeTo(0.6, 0.01));
    expect(params['preampDb'], closeTo(0.0, 0.01));
    expect(params['autoPreamp'], isFalse);
    expect(params['limiterEnabled'], isTrue);
    expect(params['limiterThresholdDb'], closeTo(0.0, 0.01));

    // All 5 Bass+ levels map cleanly to their exact Bass/Treble percentages.
    final expectedLevels = <(BoomBoxBassPlusLevel, double, double)>[
      (BoomBoxBassPlusLevel.low, 7.5, 8.25),
      (BoomBoxBassPlusLevel.medium, 9.0, 9.0),
      (BoomBoxBassPlusLevel.high, 10.5, 9.75),
      (BoomBoxBassPlusLevel.xHigh, 12.0, 11.2),
      (BoomBoxBassPlusLevel.max, 13.5, 11.2),
    ];
    for (final (lvl, expBass, expTreble) in expectedLevels) {
      ctrl.setBoomBoxBassPlusLevel(lvl);
      final p = SkiftSoundLabDsp.serializeParams(
        container.read(audioFxProvider),
        isLiveTrack: false,
      );
      expect(p['bassGainDb'], closeTo(expBass, 0.01));
      expect(p['trebleGainDb'], closeTo(expTreble, 0.01));
      expect(p['eqBands'], BoomBoxBassPlusProfile.gains10);
    }
    ctrl.setBoomBoxBassPlusLevel(BoomBoxBassPlusLevel.xHigh);

    // Sound Lab EQ and Bass/Treble edits are ignored while BoomBox Bass+ is active.
    ctrl.applyEqPreset(EqPreset.flat);
    ctrl.setEqEnabled(false);
    ctrl.setEqBand(0, 9.0);
    ctrl.setToneEnabled(false);
    ctrl.setBassGainDb(14.0);
    ctrl.setTrebleGainDb(13.0);
    ctrl.setBassFreqHz(150.0);
    ctrl.setTrebleFreqHz(7000.0);
    ctrl.resetToneModule();
    final lockedState = container.read(audioFxProvider);
    expect(lockedState.eqPreset, EqPreset.rock);
    expect(lockedState.eqEnabled, isTrue);
    expect(lockedState.toneEnabled, isTrue);
    expect(lockedState.bassGainDb, closeTo(4.0, 0.01));
    expect(lockedState.trebleGainDb, closeTo(2.5, 0.01));

    // Turning off Bass+ restores the user's original settings and unlocks EQ & Tone.
    ctrl.setBoomBoxBassPlus(false);
    expect(container.read(audioFxProvider).eqPreset, EqPreset.rock);
    ctrl.applyEqPreset(EqPreset.flat);
    ctrl.setBassGainDb(6.0);
    ctrl.setTrebleGainDb(3.5);
    expect(container.read(audioFxProvider).eqPreset, EqPreset.flat);
    expect(container.read(audioFxProvider).bassGainDb, closeTo(6.0, 0.01));
    expect(container.read(audioFxProvider).trebleGainDb, closeTo(3.5, 0.01));
  });

  test(
      'Sound Effects presets and EQ presets run simultaneously and independently',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctrl = container.read(audioFxProvider.notifier);
    await Future<void>.delayed(Duration.zero);

    // Save a custom EQ preset while Normal is active
    ctrl.applyEqPreset(EqPreset.bass);
    ctrl.setBassGainDb(8.0);
    ctrl.setTrebleGainDb(5.0);
    await ctrl.saveCustomPreset('My Bass');
    final savedEq = container.read(audioFxProvider).savedPresets.first;

    // 1. Select Slowed + Reverb -> preserves saved EQ & Tone
    ctrl.selectMacro(VibeMacro.slowedReverb);
    var fx = container.read(audioFxProvider);
    expect(fx.activeMacro, VibeMacro.slowedReverb);
    expect(fx.customMode, isFalse);
    expect(fx.speed, closeTo(VibeMacro.slowedReverb.speed, 0.001));
    expect(fx.reverbWet, closeTo(VibeMacro.slowedReverb.reverbWet, 0.001));
    expect(fx.tapeVarispeed, isTrue);
    expect(fx.bassGainDb, closeTo(8.0, 0.01));
    expect(fx.trebleGainDb, closeTo(5.0, 0.01));
    expect(fx.activeSavedPresetId, savedEq.id);

    // 2. Switch built-in EQ presets -> Slowed + Reverb stays completely untouched
    ctrl.applyEqPreset(EqPreset.signature);
    fx = container.read(audioFxProvider);
    expect(fx.activeMacro, VibeMacro.slowedReverb);
    expect(fx.customMode, isFalse);
    expect(fx.speed, closeTo(VibeMacro.slowedReverb.speed, 0.001));
    expect(fx.reverbWet, closeTo(VibeMacro.slowedReverb.reverbWet, 0.001));
    expect(fx.tapeVarispeed, isTrue);
    expect(fx.eqPreset, EqPreset.signature);

    // 3. Apply saved EQ preset (saved when Normal was active) -> Slowed + Reverb stays untouched
    ctrl.applyCustomPreset(savedEq);
    fx = container.read(audioFxProvider);
    expect(fx.activeMacro, VibeMacro.slowedReverb);
    expect(fx.customMode, isFalse);
    expect(fx.speed, closeTo(VibeMacro.slowedReverb.speed, 0.001));
    expect(fx.reverbWet, closeTo(VibeMacro.slowedReverb.reverbWet, 0.001));
    expect(fx.tapeVarispeed, isTrue);
    expect(fx.activeSavedPresetId, savedEq.id);
    expect(fx.bassGainDb, closeTo(8.0, 0.01));

    // 4. Switch to 8D Audio -> saved EQ preset & Bass/Treble remain intact
    ctrl.selectMacro(VibeMacro.spatial8d);
    fx = container.read(audioFxProvider);
    expect(fx.activeMacro, VibeMacro.spatial8d);
    expect(fx.customMode, isFalse);
    expect(fx.spatial8d, isTrue);
    expect(fx.activeSavedPresetId, savedEq.id);
    expect(fx.bassGainDb, closeTo(8.0, 0.01));
    expect(fx.trebleGainDb, closeTo(5.0, 0.01));

    // 5. Switch EQ to Flat -> 8D Audio stays active & selected
    ctrl.applyEqPreset(EqPreset.flat);
    fx = container.read(audioFxProvider);
    expect(fx.activeMacro, VibeMacro.spatial8d);
    expect(fx.customMode, isFalse);
    expect(fx.spatial8d, isTrue);
    expect(fx.eqPreset, EqPreset.flat);
  });
}
