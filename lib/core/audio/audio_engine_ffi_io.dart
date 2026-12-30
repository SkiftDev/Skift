import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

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

/// Extended bit-perfect control interface implemented by the Android platform
/// bridge and host fallback bridge without breaking existing mock/fake
/// `PlatformAudioEngineBridge` implementations.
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

/// Android MethodChannel + EventChannel bridge wired directly to Kotlin
/// `BitPerfectBridge` (`BitPerfectOutput`, `BitPerfectRoutingSink`, `DacVolume`,
/// `UsbDirectTransport`, `ExclusiveTransport`, `MixerTransport`).
class _AndroidBitPerfectBridge implements BitPerfectControlBridge {
  _AndroidBitPerfectBridge() {
    _listenEvents();
    unawaited(_refreshFromNative());
  }

  static const MethodChannel _methodChannel =
      MethodChannel('com.skift.app/bit_perfect');
  static const EventChannel _eventChannel =
      EventChannel('com.skift.app/bit_perfect_events');

  AudioEngineTelemetry _state =
      const AudioEngineTelemetry(nativeLibraryLoaded: true);
  StreamSubscription<dynamic>? _eventSub;
  void Function(AudioEngineTelemetry)? _listener;
  bool _disposed = false;

  @override
  bool get isNativeLoaded => true;

  @override
  void setOnTelemetryChanged(void Function(AudioEngineTelemetry)? listener) {
    _listener = listener;
  }

  void _listenEvents() {
    try {
      _eventSub = _eventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (_disposed) return;
          if (event is Map) {
            _applyMap(event);
          }
        },
        onError: (_) {},
      );
    } catch (_) {
      // Safe in pure unit-test environments without registered platform channels.
    }
  }

  void _applyMap(Map<Object?, Object?> map) {
    final next = AudioEngineTelemetry.fromPlatformMap(map);
    if (next != _state) {
      _state = next;
      _listener?.call(next);
    }
  }

  Future<void> _refreshFromNative() async {
    try {
      final res = await _methodChannel.invokeMethod<dynamic>('getTelemetry');
      if (!_disposed && res is Map) {
        _applyMap(res);
      }
    } catch (_) {}
  }

  Future<void> _invokeAndApply(
    String method, [
    Map<String, Object?>? args,
  ]) async {
    try {
      final res = await _methodChannel.invokeMethod<dynamic>(method, args);
      if (!_disposed && res is Map) {
        _applyMap(res);
      }
    } catch (_) {}
  }

  @override
  AudioEngineTelemetry getTelemetry() => _state;

  @override
  void setBitPerfectEnabled(bool enabled) {
    _state = _state.copyWith(
      bitPerfectEnabled: enabled,
      bitPerfectMode: enabled
          ? (_state.bitPerfectMode == BitPerfectDriverMode.off
              ? BitPerfectDriverMode.usbDirect
              : _state.bitPerfectMode)
          : BitPerfectDriverMode.off,
      isBitPerfectActive: enabled && _state.isDirectActive && _state.isExact && !_state.isDacLimited,
    );
    unawaited(_invokeAndApply('setBitPerfectEnabled', {'enabled': enabled}));
  }

  @override
  void setBitPerfectMode(BitPerfectDriverMode mode) {
    _state = _state.copyWith(
      bitPerfectMode: mode,
      bitPerfectEnabled: mode != BitPerfectDriverMode.off,
    );
    unawaited(
      _invokeAndApply('setBitPerfectMode', {'mode': mode.nativeName}),
    );
  }

  @override
  void setConvertForLimitedDac(bool enabled) {
    _state = _state.copyWith(convertForLimitedDac: enabled);
    unawaited(
      _invokeAndApply('setConvertForLimitedDac', {'enabled': enabled}),
    );
  }

  @override
  void setUsbAllowFixedVolume(bool enabled) {
    _state = _state.copyWith(usbAllowFixedVolume: enabled);
    unawaited(
      _invokeAndApply('setUsbAllowFixedVolume', {'enabled': enabled}),
    );
  }

  @override
  void setKeepDacParked(bool enabled) {
    _state = _state.copyWith(keepDacParked: enabled);
    unawaited(_invokeAndApply('setKeepDacParked', {'enabled': enabled}));
  }

  @override
  void setHardwareReplayGainEnabled(bool enabled) {
    _state = _state.copyWith(hardwareReplayGainEnabled: enabled);
    unawaited(
      _invokeAndApply('setHardwareReplayGainEnabled', {'enabled': enabled}),
    );
  }

  @override
  void setReplayGainOffsetDb(double? gainDb) {
    unawaited(
      _invokeAndApply('setReplayGainOffsetDb', {'gainDb': gainDb}),
    );
  }

  @override
  void setDsdPreference(String preference) {
    _state = _state.copyWith(dsdPreference: preference);
    unawaited(
      _invokeAndApply('setDsdPreference', {'preference': preference}),
    );
  }

  @override
  void setDsdPcmOptions({int? cutoffHz, int? gainDb}) {
    _state = _state.copyWith(
      dsdPcmCutoffHz: cutoffHz ?? _state.dsdPcmCutoffHz,
      dsdPcmGainDb: gainDb ?? _state.dsdPcmGainDb,
    );
    unawaited(
      _invokeAndApply('setDsdPcmOptions', {
        if (cutoffHz != null) 'cutoffHz': cutoffHz,
        if (gainDb != null) 'gainDb': gainDb,
      }),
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
    unawaited(
      _invokeAndApply('setOversamplingOptions', {
        if (mode != null) 'mode': mode,
        if (filter != null) 'filter': filter,
        if (dither != null) 'dither': dither,
        if (pcmToDsd != null) 'pcmToDsd': pcmToDsd,
        if (dsp64Bit != null) 'dsp64Bit': dsp64Bit,
      }),
    );
  }

  @override
  void requestUsbPermission() {
    unawaited(_invokeAndApply('requestUsbPermission'));
  }

  @override
  bool setHardwareVolume(int percent) {
    final clamped = percent.clamp(0, 100);
    if (!_state.isHardwareVolume && !_state.isSoftwareVolume) return false;
    _state = _state.copyWith(hardwareVolumePercent: clamped);
    unawaited(_invokeAndApply('setHardwareVolume', {'percent': clamped}));
    return true;
  }

  @override
  void setHardwareVolumeBypass(bool bypass) {
    setUsbAllowFixedVolume(bypass);
  }

  @override
  void setSourceMetadata({
    required String codecName,
    required int sampleRate,
    required int bitDepth,
    required int channels,
    required int bitrateKbps,
  }) {
    final safeSr = sampleRate > 0 ? sampleRate : _state.sourceSampleRate;
    final safeBits = bitDepth > 0 ? bitDepth : _state.sourceBitDepth;
    final safeCh = channels > 0 ? channels : _state.sourceChannels;
    _state = _state.copyWith(
      codecName: codecName.isNotEmpty ? codecName : _state.codecName,
      sourceSampleRate: safeSr,
      sourceBitDepth: safeBits,
      sourceChannels: safeCh,
      bitrateKbps: bitrateKbps >= 0 ? bitrateKbps : _state.bitrateKbps,
    );
    unawaited(
      _invokeAndApply('setSourceMetadata', {
        'codecName': codecName,
        'sampleRate': safeSr,
        'bitDepth': safeBits,
        'channels': safeCh,
        'bitrateKbps': bitrateKbps >= 0 ? bitrateKbps : 0,
      }),
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _listener = null;
    unawaited(_eventSub?.cancel());
    _eventSub = null;
  }
}

/// Non-Android host fallback (Windows/macOS/Linux desktop previews & tests).
class _HostFallbackAudioEngineBridge implements BitPerfectControlBridge {
  AudioEngineTelemetry _state = const AudioEngineTelemetry();
  void Function(AudioEngineTelemetry)? _listener;

  @override
  bool get isNativeLoaded => false;

  @override
  void setOnTelemetryChanged(void Function(AudioEngineTelemetry)? listener) {
    _listener = listener;
  }

  @override
  AudioEngineTelemetry getTelemetry() => _state;

  @override
  void setBitPerfectEnabled(bool enabled) {
    _state = _state.copyWith(
      bitPerfectEnabled: enabled,
      bitPerfectMode: enabled
          ? (_state.bitPerfectMode == BitPerfectDriverMode.off
              ? BitPerfectDriverMode.usbDirect
              : _state.bitPerfectMode)
          : BitPerfectDriverMode.off,
      isBitPerfectActive: enabled && _state.isDirectOutput,
    );
    _listener?.call(_state);
  }

  @override
  void setBitPerfectMode(BitPerfectDriverMode mode) {
    _state = _state.copyWith(
      bitPerfectMode: mode,
      bitPerfectEnabled: mode != BitPerfectDriverMode.off,
      isBitPerfectActive: mode != BitPerfectDriverMode.off && _state.isDirectOutput,
    );
    _listener?.call(_state);
  }

  @override
  void setConvertForLimitedDac(bool enabled) {
    _state = _state.copyWith(convertForLimitedDac: enabled);
    _listener?.call(_state);
  }

  @override
  void setUsbAllowFixedVolume(bool enabled) {
    _state = _state.copyWith(usbAllowFixedVolume: enabled);
    _listener?.call(_state);
  }

  @override
  void setKeepDacParked(bool enabled) {
    _state = _state.copyWith(keepDacParked: enabled);
    _listener?.call(_state);
  }

  @override
  void setHardwareReplayGainEnabled(bool enabled) {
    _state = _state.copyWith(hardwareReplayGainEnabled: enabled);
    _listener?.call(_state);
  }

  @override
  void setReplayGainOffsetDb(double? gainDb) {}

  @override
  void setDsdPreference(String preference) {
    _state = _state.copyWith(dsdPreference: preference);
    _listener?.call(_state);
  }

  @override
  void setDsdPcmOptions({int? cutoffHz, int? gainDb}) {
    _state = _state.copyWith(
      dsdPcmCutoffHz: cutoffHz ?? _state.dsdPcmCutoffHz,
      dsdPcmGainDb: gainDb ?? _state.dsdPcmGainDb,
    );
    _listener?.call(_state);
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
    _listener?.call(_state);
  }

  @override
  void requestUsbPermission() {}

  @override
  bool setHardwareVolume(int percent) {
    if (!_state.isHardwareVolume && !_state.isSoftwareVolume) return false;
    _state = _state.copyWith(hardwareVolumePercent: percent.clamp(0, 100));
    _listener?.call(_state);
    return true;
  }

  @override
  void setHardwareVolumeBypass(bool bypass) {
    setUsbAllowFixedVolume(bypass);
  }

  @override
  void setSourceMetadata({
    required String codecName,
    required int sampleRate,
    required int bitDepth,
    required int channels,
    required int bitrateKbps,
  }) {
    final safeSr = sampleRate > 0 ? sampleRate : _state.sourceSampleRate;
    final safeBits = bitDepth > 0 ? bitDepth : _state.sourceBitDepth;
    final safeCh = channels > 0 ? channels : _state.sourceChannels;
    _state = _state.copyWith(
      codecName: codecName.isNotEmpty ? codecName : _state.codecName,
      sourceSampleRate: safeSr,
      sourceBitDepth: safeBits,
      sourceChannels: safeCh,
      bitrateKbps: bitrateKbps >= 0 ? bitrateKbps : _state.bitrateKbps,
      outputSampleRate: 48000,
      outputBitDepth: 16,
    );
  }

  @override
  void dispose() {
    _listener = null;
  }
}

PlatformAudioEngineBridge createPlatformAudioEngineBridge() {
  if (Platform.isAndroid) {
    return _AndroidBitPerfectBridge();
  }
  return _HostFallbackAudioEngineBridge();
}
