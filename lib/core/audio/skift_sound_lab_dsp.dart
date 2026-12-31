import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/audio_fx_state.dart';
import 'spatial_dsp_ffi.dart';

/// Platform bridge for the real-time 11-module native Sound Lab DSP engine
/// (`com.skift.app/sound_lab_dsp`) attached to Media3 ExoPlayer on Android.
///
/// Also coordinates the live pause-tail [AudioTrack] drain so Convolution Reverb
/// and Stereo Delay tails audibly ring out when playback is suddenly paused.
class SkiftSoundLabDsp {
  SkiftSoundLabDsp({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.skift.app/sound_lab_dsp';

  final MethodChannel _channel;
  bool _sending = false;
  Map<String, dynamic>? _pending;
  Completer<bool>? _receipt;

  // Keep one in flight and one replaceable snapshot. Even when the last
  // drag event arrives while Android is busy it is sent on acknowledgement.
  Future<bool> _send(Map<String, dynamic> payload) async {
    if (_sending) {
      _pending = payload;
      return (_receipt ??= Completer<bool>()).future;
    }
    _sending = true;
    try {
      return await _channel.invokeMethod<bool>('updateParams', payload) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } finally {
      _sending = false;
      final next = _pending;
      final receipt = _receipt;
      _pending = null;
      _receipt = null;
      if (next != null) receipt!.complete(_send(next));
    }
  }

  /// Pure helper determining whether pausing playback should drain an audible
  /// Reverb or Stereo Delay tail.
  static bool shouldDrainPauseTail(
    AudioFxState fx, {
    required bool isLiveTrack,
  }) {
    if (isLiveTrack || fx.masterBypass || !fx.soundLabFxEnabled) return false;
    return fx.reverbWet > 0.01 || fx.delayMix > 0.01;
  }

  /// Pure serializer mapping [AudioFxState] to the validated parameter map
  /// consumed by `SkiftDspParams.fromMap` on the native audio thread.
  static Map<String, dynamic> serializeParams(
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
  }) {
    final autoEqBands = fx.activeAutoEq?.bands ??
        const <double>[
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
        ];
    final safeEqBands = List<double>.generate(
      10,
      (i) => i < fx.eqBands.length ? fx.eqBands[i].clamp(-15.0, 15.0) : 0.0,
    );
    final safeAutoEq = List<double>.generate(
      10,
      (i) => i < autoEqBands.length ? autoEqBands[i].clamp(-15.0, 15.0) : 0.0,
    );

    final autoEqFilters = fx.activeAutoEq?.filters
            .take(64)
            .map(
              (f) => <String, dynamic>{
                'type': ParametricFilterType.fromAutoEqCode(f.type).id,
                'freqHz': f.freq.clamp(20.0, 24000.0),
                'gainDb': f.gain.clamp(-36.0, 36.0),
                'q': f.q.clamp(0.1, 30.0),
                'channel': f.channel.id,
                'enabled': f.enabled,
              },
            )
            .toList(growable: false) ??
        const <Map<String, dynamic>>[];
    final autoEqPreampDb = (fx.activeAutoEq?.preamp ?? 0.0).clamp(-24.0, 12.0);
    final safeGraphicBands = fx.activeGraphicGains
        .take(32)
        .map((g) => g.clamp(-15.0, 15.0))
        .toList(growable: false);
    final safeParametricBands = fx.parametricBands
        .take(64)
        .map(
          (b) => <String, dynamic>{
            'id': b.id,
            'type': b.type.id,
            'freqHz': b.freqHz.clamp(20.0, 24000.0),
            'gainDb': b.gainDb.clamp(-36.0, 36.0),
            'q': b.q.clamp(0.1, 12.0),
            'channel': b.channel.id,
            'enabled': b.enabled,
          },
        )
        .toList(growable: false);

    final effectiveBorderGain = dspBorderGain ?? fx.lab.dspBorderGain;
    final effectiveDvc = dvcEnabled ?? fx.lab.dvcEnabled;
    final effectiveNoDvcHeadroomDb =
        (noDvcHeadroomDb ?? fx.lab.noDvcHeadroomDb).clamp(-24.0, 0.0);
    final effectiveScaledLim =
        scaledLimiterThreshold ?? fx.lab.scaledLimiterThreshold;
    // Apply BoomBox Bass+, isolated BoomBox Bass dial, and listening contour
    // at the bridge without overwriting the user's saved Sound Lab EQ or tone
    // settings.
    final bassPlus = fx.boomBoxBassPlus;
    final bassPlusLevel = fx.boomBoxBassPlusLevel;
    final contour = fx.loudnessContour;
    final boomBoxBass = bassPlus ? 0.0 : fx.boomBoxBassDb.clamp(0.0, 15.0);
    final hasBoomBoxOverlay = contour || boomBoxBass > 0.01;
    final useTone = bassPlus || fx.toneEnabled || !hasBoomBoxOverlay;
    final baseBassDb = bassPlus ? bassPlusLevel.bassGainDb : fx.bassGainDb;
    final baseTrebleDb =
        bassPlus ? bassPlusLevel.trebleGainDb : fx.trebleGainDb;
    final clampedBassDb =
        ((useTone ? baseBassDb : 0.0) + boomBoxBass + (contour ? 3.5 : 0.0))
            .clamp(0.0, 15.0);
    final clampedTrebleDb =
        ((useTone ? baseTrebleDb : 0.0) + (contour ? 1.5 : 0.0))
            .clamp(0.0, 15.0);
    final effectiveBassFreq =
        bassPlus ? BoomBoxBassPlusProfile.bassFreqHz : fx.bassFreqHz;
    final effectiveBassQ = bassPlus ? BoomBoxBassPlusProfile.bassQ : fx.bassQ;
    final effectiveTrebleFreq =
        bassPlus ? BoomBoxBassPlusProfile.trebleFreqHz : fx.trebleFreqHz;
    final effectiveTrebleQ =
        bassPlus ? BoomBoxBassPlusProfile.trebleQ : fx.trebleQ;
    final effectiveEqEnabled = bassPlus ? true : fx.eqEnabled;
    final effectiveEqMode = bassPlus ? EqMode.graphic.id : fx.eqMode.id;
    final effectiveBandCount = bassPlus ? 10 : fx.graphicBandCount;
    final effectiveGraphicBands =
        bassPlus ? BoomBoxBassPlusProfile.gains10 : safeGraphicBands;
    final effectiveEqBands =
        bassPlus ? BoomBoxBassPlusProfile.gains10 : safeEqBands;
    final effectivePreampDb =
        bassPlus ? BoomBoxBassPlusProfile.preampDb : fx.preampDb;
    final effectiveAutoPreamp =
        bassPlus ? BoomBoxBassPlusProfile.autoPreamp : fx.autoPreamp;
    final effectiveLimiterEnabled =
        bassPlus ? BoomBoxBassPlusProfile.limiterEnabled : fx.limiterEnabled;
    final effectiveLimiterThreshold = bassPlus
        ? BoomBoxBassPlusProfile.limiterThresholdDb
        : fx.limiterThresholdDb;

    final fxOn = fx.soundLabFxEnabled;

    return <String, dynamic>{
      'masterBypass': fx.masterBypass,
      if (initial) 'initial': true,
      ...fx.lab.toJson(),
      'dspBorderGain': effectiveBorderGain,
      'smoothGains': effectiveBorderGain,
      'dvcEnabled': effectiveDvc,
      'noDvcHeadroomDb': effectiveNoDvcHeadroomDb,
      'masterVolumeDb': masterVolumeDb.clamp(-200.0, 10.0),
      'softwareMasterVolume': softwareMasterVolume,
      'scaledLimiterThreshold': effectiveScaledLim,
      'panLaw': constantPower || fx.lab.constantPower ? 'constantPower' : 'linear',
      'autoPreamp': effectiveAutoPreamp,
      'liveBroadcastBypass': isLiveTrack,
      // Module 01: Tempo & Tape
      'tapeWobble': fxOn ? fx.tapeWobble.clamp(0.0, 1.0) : 0.0,
      'vinylCrackle': fxOn ? fx.vinylCrackle.clamp(0.0, 1.0) : 0.0,
      // Module 03: Convolution-Style Reverb
      'reverbSpace': fx.reverbSpace.id,
      'reverbWet': fxOn ? fx.reverbWet.clamp(0.0, 1.0) : 0.0,
      'reverbDecay': fx.reverbDecay.clamp(0.3, 8.0),
      'reverbPreDelayMs': fx.reverbPreDelayMs.clamp(0.0, 200.0),
      'reverbHfDampingHz': fx.reverbHfDampingHz.clamp(800.0, 16000.0),
      // Module 04: Stereo Delay
      'delayPingPong': fx.delayPingPong,
      'delayMix': fxOn ? fx.delayMix.clamp(0.0, 1.0) : 0.0,
      'delayTimeMs': fx.delayTimeMs.clamp(20.0, 1000.0),
      'delayFeedback': fx.delayFeedback.clamp(0.0, 0.90),
      'delayToneHz': fx.delayToneHz.clamp(400.0, 14000.0),
      // Module 05: Stutter Gate & Auto-Pan
      'stutterShape': fx.stutterShape.id,
      'stutterDepth': fxOn ? fx.stutterDepth.clamp(0.0, 1.0) : 0.0,
      'stutterRateHz': fx.stutterRateHz.clamp(0.5, 24.0),
      'autoPanDepth': fxOn ? fx.autoPanDepth.clamp(0.0, 1.0) : 0.0,
      'autoPanRateHz': fx.autoPanRateHz.clamp(0.1, 10.0),
      // Module 06: Saturation, Bitcrusher & Chorus
      'overdrive': fxOn ? fx.overdrive.clamp(0.0, 1.0) : 0.0,
      'bitcrusher': fxOn ? fx.bitcrusher.clamp(0.0, 1.0) : 0.0,
      'chorusMix': fxOn ? fx.chorusMix.clamp(0.0, 1.0) : 0.0,
      'chorusRateHz': fx.chorusRateHz.clamp(0.1, 8.0),
      // Module 07: Skift EQ Stage 1 Parallel LP Bass & HP Treble (Band.y maps 0..15 dB -> [0..1])
      'toneEnabled': bassPlus || fx.toneEnabled || hasBoomBoxOverlay,
      'bassGainDb': clampedBassDb,
      'bassNorm': (clampedBassDb / 15.0).clamp(0.0, 1.0),
      'bassFreqHz': effectiveBassFreq.clamp(20.0, 250.0),
      'bassQ': effectiveBassQ.clamp(0.1, 2.0),
      'trebleGainDb': clampedTrebleDb,
      'trebleNorm': (clampedTrebleDb / 15.0).clamp(0.0, 1.0),
      'trebleFreqHz': effectiveTrebleFreq.clamp(5000.0, 15000.0),
      'trebleQ': effectiveTrebleQ.clamp(0.1, 2.0),
      // Module 08: Dynamics Compressor
      'compMix': fxOn ? fx.compMix.clamp(0.0, 1.0) : 0.0,
      'compThresholdDb': fx.compThresholdDb.clamp(-45.0, 0.0),
      'compRatio': fx.compRatio.clamp(1.5, 20.0),
      'compMakeupDb': fx.compMakeupDb.clamp(0.0, 15.0),
      'compAttackMs': fx.compAttackMs.clamp(1.0, 100.0),
      'compReleaseMs': fx.compReleaseMs.clamp(30.0, 600.0),
      // Module 09: Spatial, StereoX Pro Expander, Smart Mono, BS2B Crossfeed & Audio Services
      'spatialAudioService':
          fxOn ? fx.spatialAudioService.id : SpatialAudioService.off.id,
      'spatial8d': fxOn && fx.spatial8d,
      'stereoPan': fxOn ? fx.stereoPan.clamp(-1.0, 1.0) : 0.0,
      'stereoWidth': fxOn ? fx.stereoWidth.clamp(0.0, 2.0) : 1.0,
      'orbit8dSpeedHz': fx.orbit8dSpeedHz.clamp(0.05, 1.50),
      'monoDownmix': fxOn && fx.monoDownmix,
      'swapChannels': fxOn && fx.swapChannels,
      'monoMode': fx.monoMode.id,
      'monoBassHz': fxOn ? fx.monoBassHz.clamp(0.0, 300.0) : 0.0,
      'stereoExpander': fxOn ? fx.stereoExpander.clamp(0.0, 1.0) : 0.0,
      'centerFocusDb': fxOn ? fx.centerFocusDb.clamp(-6.0, 6.0) : 0.0,
      'crossfeedLevel': fxOn ? fx.crossfeedLevel.clamp(0.0, 1.0) : 0.0,
      'crossfeedPreset': fx.crossfeedPreset,
      'autoIspHeadroom': fx.autoIspHeadroom,
      // Module 10: Graphic (5–32) and Parametric (64) EQ, Preamp, Limiter & Filter
      'eqEnabled': effectiveEqEnabled,
      'eqMode': effectiveEqMode,
      'graphicBandCount': effectiveBandCount,
      'graphicBands': effectiveGraphicBands,
      'parametricBands': safeParametricBands,
      'preampDb': effectivePreampDb.clamp(-24.0, 24.0),
      'limiterEnabled': effectiveLimiterEnabled,
      'limiterThresholdDb': effectiveLimiterThreshold.clamp(-24.0, 0.0),
      'eqBands': effectiveEqBands,
      'filterType': fx.filterType.id,
      'filterCutoffNorm': fx.filterCutoffNorm.clamp(0.0, 1.0),
      'filterResonanceQ': fx.filterResonanceQ.clamp(0.5, 18.0),
      // Module 11: Headphone AutoEQ (Native Parametric Filters + 10-Band fallback)
      'autoEqBands': safeAutoEq,
      'autoEqPreampDb': autoEqPreampDb,
      'autoEqFilters': autoEqFilters,
      // Stage 12: Transparent Look-Ahead True-Peak Volume Maximizer (1.0..2.0)
      if (volumeBoost != null) 'volumeBoost': volumeBoost.clamp(1.0, 2.0),
    };
  }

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
    if (kIsWeb) return false;
    try {
      final payload = serializeParams(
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
      );
      return await _send(payload);
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Updates only the Stage 12 Look-Ahead True-Peak Volume Maximizer (`1.0..2.0`)
  /// on the native audio thread without re-serializing all 11 creative FX modules.
  Future<bool> setVolumeBoost(double volumeBoost) async {
    if (kIsWeb) return false;
    try {
      final res = await _channel.invokeMethod<bool>(
        'setVolumeBoost',
        <String, dynamic>{'volumeBoost': volumeBoost.clamp(1.0, 2.0)},
      );
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Starts draining the live Reverb & Delay tail into the dedicated Android
  /// [AudioTrack] when music is paused.
  Future<bool> beginPauseTail() async {
    if (kIsWeb) return false;
    try {
      final res = await _channel.invokeMethod<bool>('beginPauseTail');
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Cancels any active pause tail (on resume, seek, track switch, stop, or bypass).
  Future<void> cancelPauseTail({bool clearBuffers = false}) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<bool>(
        'cancelPauseTail',
        <String, dynamic>{'clearBuffers': clearBuffers},
      );
    } on MissingPluginException {
      // Unsupported platform or headless widget test.
    } on PlatformException {
      // Safe no-op.
    }
  }

  /// Clears DSP delay/reverb/filter state cleanly when starting a new track.
  Future<void> clearBuffers() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<bool>('clearBuffers');
    } on MissingPluginException {
      // Unsupported platform or headless widget test.
    } on PlatformException {
      // Safe no-op.
    }
  }

  /// Linear response from the native render plan. Left dB values precede right
  /// dB values on a shared log grid from 20 Hz to 20 kHz. Dynamic gain
  /// reduction and nonlinear effects are excluded.
  Future<List<double>?> getResponseCurve({int points = 512}) async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<List<double>>(
        'getResponseCurve',
        <String, int>{'points': points.clamp(256, 512).toInt()},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Fetches live native DSP telemetry (gain reduction dB, limiter GR, tail active flag, sample rate).
  Future<Map<String, dynamic>?> getTelemetry() async {
    if (kIsWeb) return null;
    try {
      final raw =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('getTelemetry');
      if (raw == null) return null;
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Fetches live 48-band log-frequency FFT spectrum bars (`0.0..1.0`) from the
  /// native post-DSP PCM tap for rendering behind the Equalizer curve graph.
  /// [stereo] appends L/R RMS, L/R peaks and Hz. [drivers] then appends
  /// linear bass pressure and kick onset for each driver, left first.
  Future<List<double>?> getSpectrumBands({
    int bands = 48,
    bool stereo = false,
    bool drivers = false,
  }) async {
    if (kIsWeb) return null;
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'getSpectrumBands',
        <String, dynamic>{
          'bands': bands.clamp(16, 64),
          if (stereo) 'stereo': true,
          if (drivers) 'drivers': true,
        },
      );
      if (raw == null || raw.isEmpty) return null;
      return List<double>.generate(
        raw.length,
        (i) {
          final e = raw[i];
          if (e is! num || !e.isFinite) return 0.0;
          if (stereo && i >= bands.clamp(16, 64)) return e.toDouble();
          return e.toDouble().clamp(0.0, 1.0);
        },
        growable: false,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Probes Android hardware spatial audio support (`AudioManager.spatializer`,
  /// OEM Dolby Atmos / DTS / Dirac audio effect descriptors).
  Future<AudioServiceCapabilities> getAudioServiceCapabilities() async {
    if (kIsWeb) return const AudioServiceCapabilities();
    try {
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('getAudioServiceCapabilities');
      return AudioServiceCapabilities.fromMap(raw);
    } on MissingPluginException {
      return const AudioServiceCapabilities();
    } on PlatformException {
      return const AudioServiceCapabilities();
    }
  }

  /// Opens the device's system Dolby Atmos / Sound Effects settings screen
  /// when available on Android.
  Future<bool> openSystemSpatialSettings() async {
    if (kIsWeb) return false;
    try {
      final res =
          await _channel.invokeMethod<bool>('openSystemSpatialSettings');
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Loads a custom `.wav` FIR Impulse Response (16/24/32-bit PCM or float32,
  /// mono/stereo/4-ch true-stereo) into the native C++ Dirac Live partitioned
  /// FFT convolver off the audio thread.
  Future<bool> loadSpatialFirWav(String wavPath) async {
    if (kIsWeb || wavPath.trim().isEmpty) return false;
    try {
      final res = await _channel.invokeMethod<bool>(
        'loadSpatialFirWav',
        <String, dynamic>{'path': wavPath.trim()},
      );
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Clears any custom `.wav` FIR impulse response and restores the built-in
  /// mixed-phase Dirac reference FIR.
  Future<bool> clearSpatialFirWav() async {
    if (kIsWeb) return false;
    SpatialDspFfi.instance.clearFirWav();
    try {
      final res = await _channel.invokeMethod<bool>('clearSpatialFirWav');
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Updates live 3D HRTF head-tracking orientation (degrees) via lock-free
  /// FFI fast-path when loaded, falling back to MethodChannel.
  Future<bool> setHeadPose({
    required double yawDeg,
    required double pitchDeg,
  }) async {
    if (kIsWeb) return false;
    if (SpatialDspFfi.instance
        .setHeadPose(yawDeg: yawDeg, pitchDeg: pitchDeg)) {
      return true;
    }
    try {
      final res = await _channel.invokeMethod<bool>(
        'setHeadPose',
        <String, dynamic>{
          'yawDeg': yawDeg.clamp(-180.0, 180.0),
          'pitchDeg': pitchDeg.clamp(-90.0, 90.0),
        },
      );
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Reads real-time C++17 Spatial DSP telemetry (active mode, HW passthrough,
  /// custom FIR taps, MQA 36-bit sync detection, coherence, processing µs).
  Future<Map<String, dynamic>?> getSpatialTelemetry() async {
    if (kIsWeb) return null;
    final ffiTel = SpatialDspFfi.instance.readTelemetry();
    if (ffiTel != null) {
      return <String, dynamic>{
        'activeMode': ffiTel.activeMode,
        'sampleRate': ffiTel.sampleRate,
        'inputChannels': ffiTel.inputChannels,
        'hardwareAtmosActive': ffiTel.hardwareAtmosActive,
        'hardwarePassthrough': ffiTel.hardwarePassthrough,
        'customFirLoaded': ffiTel.customFirLoaded,
        'firTapCount': ffiTel.firTapCount,
        'mqaSyncDetected': ffiTel.mqaSyncDetected,
        'crossfading': ffiTel.crossfading,
        'coherenceEstimate': ffiTel.coherenceEstimate,
        'headYawDeg': ffiTel.headYawDeg,
        'headPitchDeg': ffiTel.headPitchDeg,
        'outputPeakDbfs': ffiTel.outputPeakDbfs,
        'processingMicros': ffiTel.processingMicros,
      };
    }
    try {
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('getSpatialTelemetry');
      if (raw == null) return null;
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
