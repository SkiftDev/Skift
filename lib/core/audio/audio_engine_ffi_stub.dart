import 'audio_engine_telemetry.dart';

abstract class PlatformAudioEngineBridge {
  bool get isNativeLoaded;
  AudioEngineTelemetry getTelemetry();
  void setBitPerfectEnabled(bool enabled);
  bool setHardwareVolume(int percent);
  void setHardwareVolumeBypass(bool bypass);
  void setSourceMetadata({
    required String codecName,
    required int sampleRate,
    required int bitDepth,
    required int channels,
    required int bitrateKbps,
  });
  void dispose();
}

abstract class BitPerfectControlBridge implements PlatformAudioEngineBridge {
  void setOnTelemetryChanged(void Function(AudioEngineTelemetry)? listener);
  void setBitPerfectMode(BitPerfectDriverMode mode);
  void setConvertForLimitedDac(bool enabled);
  void setUsbAllowFixedVolume(bool enabled);
  void setKeepDacParked(bool enabled);
  void setHardwareReplayGainEnabled(bool enabled);
  void setReplayGainOffsetDb(double? gainDb);
  void setDsdPreference(String preference);
  void setDsdPcmOptions({int? cutoffHz, int? gainDb});
  void setOversamplingOptions({
    String? mode,
    String? filter,
    String? dither,
    String? pcmToDsd,
    bool? dsp64Bit,
  });
  void requestUsbPermission();
}

class _WebStubAudioEngineBridge implements BitPerfectControlBridge {
  AudioEngineTelemetry _state = const AudioEngineTelemetry();

  @override
  bool get isNativeLoaded => false;

  @override
  void setOnTelemetryChanged(void Function(AudioEngineTelemetry)? listener) {}

  @override
  AudioEngineTelemetry getTelemetry() => _state;

  @override
  void setBitPerfectEnabled(bool enabled) {
    _state = _state.copyWith(
      bitPerfectEnabled: enabled,
      bitPerfectMode: enabled
          ? BitPerfectDriverMode.usbDirect
          : BitPerfectDriverMode.off,
      isBitPerfectActive: enabled && _state.isDirectOutput,
    );
  }

  @override
  void setBitPerfectMode(BitPerfectDriverMode mode) {
    _state = _state.copyWith(
      bitPerfectMode: mode,
      bitPerfectEnabled: mode != BitPerfectDriverMode.off,
      isBitPerfectActive:
          mode != BitPerfectDriverMode.off && _state.isDirectOutput,
    );
  }

  @override
  void setConvertForLimitedDac(bool enabled) {
    _state = _state.copyWith(convertForLimitedDac: enabled);
  }

  @override
  void setUsbAllowFixedVolume(bool enabled) {
    _state = _state.copyWith(usbAllowFixedVolume: enabled);
  }

  @override
  void setKeepDacParked(bool enabled) {
    _state = _state.copyWith(keepDacParked: enabled);
  }

  @override
  void setHardwareReplayGainEnabled(bool enabled) {
    _state = _state.copyWith(hardwareReplayGainEnabled: enabled);
  }

  @override
  void setReplayGainOffsetDb(double? gainDb) {}

  @override
  void setDsdPreference(String preference) {
    _state = _state.copyWith(dsdPreference: preference);
  }

  @override
  void setDsdPcmOptions({int? cutoffHz, int? gainDb}) {
    _state = _state.copyWith(
      dsdPcmCutoffHz: cutoffHz ?? _state.dsdPcmCutoffHz,
      dsdPcmGainDb: gainDb ?? _state.dsdPcmGainDb,
    );
  }

  @override
  void setOversamplingOptions({
    String? mode,
    String? filter,
    String? dither,
    String? pcmToDsd,
    bool? dsp64Bit,
  }) {
    _state = _state.copyWith(
      oversamplingMode: mode ?? _state.oversamplingMode,
      resamplerFilter: filter ?? _state.resamplerFilter,
      ditherMode: dither ?? _state.ditherMode,
      pcmToDsdMode: pcmToDsd ?? _state.pcmToDsdMode,
      dsp64BitPrecision: dsp64Bit ?? _state.dsp64BitPrecision,
    );
  }

  @override
  void requestUsbPermission() {}

  @override
  bool setHardwareVolume(int percent) => false;

  @override
  void setHardwareVolumeBypass(bool bypass) {}

  @override
  void setSourceMetadata({
    required String codecName,
    required int sampleRate,
    required int bitDepth,
    required int channels,
    required int bitrateKbps,
  }) {
    _state = _state.copyWith(
      codecName: codecName,
      sourceSampleRate: sampleRate,
      sourceBitDepth: bitDepth,
      sourceChannels: channels,
      bitrateKbps: bitrateKbps,
    );
  }

  @override
  void dispose() {}
}

PlatformAudioEngineBridge createPlatformAudioEngineBridge() =>
    _WebStubAudioEngineBridge();
