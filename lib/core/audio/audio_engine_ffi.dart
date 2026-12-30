import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/audio_fx_state.dart';
import '../models/media_track.dart';
import '../network/resolved_audio_stream.dart';
import 'audio_engine_ffi_stub.dart'
    if (dart.library.ffi) 'audio_engine_ffi_io.dart';
import 'audio_engine_telemetry.dart';

export 'audio_engine_ffi_stub.dart'
    if (dart.library.ffi) 'audio_engine_ffi_io.dart'
    show BitPerfectControlBridge, PlatformAudioEngineBridge;
export 'audio_engine_telemetry.dart';

/// Riverpod controller binding Flutter UI to the native bit-perfect Android
/// bit-perfect audio engine (`BitPerfectRoutingSink` + `BitPerfectOutput` +
/// `DacVolume` + libusb UAC 1.0/2.0 + Oboe AAudio Exclusive + Android 14 Mixer).
class AudioEngineController extends StateNotifier<AudioEngineTelemetry> {
  AudioEngineController({
    PlatformAudioEngineBridge? bridge,
    this.onBitPerfectChanged,
  })  : _bridge = bridge ?? createPlatformAudioEngineBridge(),
        super(const AudioEngineTelemetry()) {
    state = _bridge.getTelemetry();
    final ctrlBridge = _bridge;
    if (ctrlBridge is BitPerfectControlBridge) {
      ctrlBridge.setOnTelemetryChanged((next) {
        if (mounted && next != state) {
          final bpChanged = next.bitPerfectEnabled != state.bitPerfectEnabled;
          state = next;
          if (bpChanged) {
            onBitPerfectChanged?.call(next.bitPerfectEnabled);
          }
        }
      });
    }
  }

  final PlatformAudioEngineBridge _bridge;
  final void Function(bool enabled)? onBitPerfectChanged;
  Timer? _pollTimer;

  bool get isNativeLoaded => _bridge.isNativeLoaded;

  AudioEngineTelemetry get currentTelemetry => state;

  void refreshTelemetry() {
    final next = _bridge.getTelemetry();
    if (next != state) {
      state = next;
    }
  }

  void setBitPerfectEnabled(bool enabled) {
    _bridge.setBitPerfectEnabled(enabled);
    refreshTelemetry();
    onBitPerfectChanged?.call(enabled);
  }

  void setBitPerfectMode(BitPerfectDriverMode mode) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setBitPerfectMode(mode);
    } else {
      b.setBitPerfectEnabled(mode != BitPerfectDriverMode.off);
    }
    refreshTelemetry();
    onBitPerfectChanged?.call(mode != BitPerfectDriverMode.off);
  }

  void setConvertForLimitedDac(bool enabled) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setConvertForLimitedDac(enabled);
      refreshTelemetry();
    }
  }

  void setUsbAllowFixedVolume(bool enabled) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setUsbAllowFixedVolume(enabled);
      refreshTelemetry();
    } else {
      b.setHardwareVolumeBypass(enabled);
      refreshTelemetry();
    }
  }

  void setKeepDacParked(bool enabled) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setKeepDacParked(enabled);
      refreshTelemetry();
    }
  }

  void setHardwareReplayGainEnabled(bool enabled) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setHardwareReplayGainEnabled(enabled);
      refreshTelemetry();
    }
  }

  void setReplayGainOffsetDb(double? gainDb) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setReplayGainOffsetDb(gainDb);
    }
  }

  void setDsdPreference(String preference) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setDsdPreference(preference);
      refreshTelemetry();
    }
  }

  void setDsdPcmOptions({int? cutoffHz, int? gainDb}) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setDsdPcmOptions(cutoffHz: cutoffHz, gainDb: gainDb);
      refreshTelemetry();
    }
  }

  void setOversamplingOptions({
    String? mode,
    String? filter,
    String? dither,
    String? pcmToDsd,
    bool? dsp64Bit,
  }) {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.setOversamplingOptions(
        mode: mode,
        filter: filter,
        dither: dither,
        pcmToDsd: pcmToDsd,
        dsp64Bit: dsp64Bit,
      );
      refreshTelemetry();
    }
  }

  void requestUsbPermission() {
    final b = _bridge;
    if (b is BitPerfectControlBridge) {
      b.requestUsbPermission();
    }
  }

  void toggleBitPerfect() {
    setBitPerfectEnabled(!state.bitPerfectEnabled);
  }

  bool setHardwareVolume(int percent) {
    final ok = _bridge.setHardwareVolume(percent.clamp(0, 100));
    refreshTelemetry();
    return ok;
  }

  void setHardwareVolumeBypass(bool bypass) {
    _bridge.setHardwareVolumeBypass(bypass);
    refreshTelemetry();
  }

  void syncSourceFromPlayback({
    ResolvedAudioStream? activeStream,
    MediaTrack? track,
    StreamQuality? quality,
  }) {
    if (activeStream != null) {
      final codec = activeStream.isLossless
          ? 'FLAC'
          : (activeStream.codec.isNotEmpty
              ? activeStream.codec.toUpperCase()
              : (activeStream.resolvedContainer.isNotEmpty
                  ? activeStream.resolvedContainer.toUpperCase()
                  : 'AAC-LC'));
      final sampleRate = activeStream.sampleRateHz > 0
          ? activeStream.sampleRateHz
          : (activeStream.isHiRes ? 96000 : 44100);
      final bitDepth = activeStream.bitDepth > 0
          ? activeStream.bitDepth
          : (activeStream.isHiRes ? 24 : 16);
      final channels = activeStream.channels > 0 ? activeStream.channels : 2;
      _bridge.setSourceMetadata(
        codecName: codec,
        sampleRate: sampleRate,
        bitDepth: bitDepth,
        channels: channels,
        bitrateKbps: activeStream.bitrateKbps,
      );
      refreshTelemetry();
      return;
    }

    if (track != null) {
      final isLossless =
          quality == StreamQuality.lossless || quality == StreamQuality.hires;
      _bridge.setSourceMetadata(
        codecName: isLossless ? 'FLAC' : 'AAC-LC',
        sampleRate: quality == StreamQuality.hires ? 96000 : 44100,
        bitDepth: quality == StreamQuality.hires ? 24 : 16,
        channels: 2,
        bitrateKbps: isLossless ? 0 : 130,
      );
      refreshTelemetry();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _bridge.dispose();
    super.dispose();
  }
}
