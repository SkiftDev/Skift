import '../models/audio_fx_state.dart';

/// Immutable snapshot of real-time native C++17 Spatial DSP telemetry.
class SpatialDspTelemetry {
  const SpatialDspTelemetry({
    this.activeMode = 0,
    this.sampleRate = 48000,
    this.inputChannels = 2,
    this.hardwareAtmosActive = false,
    this.hardwarePassthrough = false,
    this.customFirLoaded = false,
    this.firTapCount = 0,
    this.mqaSyncDetected = false,
    this.crossfading = false,
    this.coherenceEstimate = 0.0,
    this.headYawDeg = 0.0,
    this.headPitchDeg = 0.0,
    this.outputPeakDbfs = -120.0,
    this.processingMicros = 0.0,
  });

  final int activeMode;
  final int sampleRate;
  final int inputChannels;
  final bool hardwareAtmosActive;
  final bool hardwarePassthrough;
  final bool customFirLoaded;
  final int firTapCount;
  final bool mqaSyncDetected;
  final bool crossfading;
  final double coherenceEstimate;
  final double headYawDeg;
  final double headPitchDeg;
  final double outputPeakDbfs;
  final double processingMicros;
}

/// Web / non-FFI no-op binding for `libskift_spatial_dsp.so`.
class SpatialDspFfi {
  SpatialDspFfi._();
  static final SpatialDspFfi instance = SpatialDspFfi._();

  bool get isAvailable => false;

  bool setMode(SpatialAudioService service) => false;
  bool setBypass(bool bypassed) => false;
  bool setHeadPose({required double yawDeg, required double pitchDeg}) => false;
  bool clearFirWav() => false;
  SpatialDspTelemetry? readTelemetry() => null;
}
