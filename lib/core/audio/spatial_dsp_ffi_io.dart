import 'dart:ffi' as ffi;
import 'dart:io' show Platform;

import '../models/audio_fx_state.dart';

/// Mirrors `struct SkiftSpatialTelemetry` in `spatial_dsp_abi.h` 1:1.
final class _NativeSpatialTelemetryStruct extends ffi.Struct {
  @ffi.Int32()
  external int activeMode;
  @ffi.Int32()
  external int sampleRate;
  @ffi.Int32()
  external int inputChannels;
  @ffi.Int32()
  external int reservedSlot0;
  @ffi.Int32()
  external int hardwareAtmosActive;
  @ffi.Int32()
  external int hardwarePassthrough;
  @ffi.Int32()
  external int customFirLoaded;
  @ffi.Int32()
  external int firTapCount;
  @ffi.Int32()
  external int mqaSyncDetected;
  @ffi.Int32()
  external int crossfading;
  @ffi.Float()
  external double coherenceEstimate;
  @ffi.Float()
  external double headYawDeg;
  @ffi.Float()
  external double headPitchDeg;
  @ffi.Float()
  external double outputPeakDbfs;
  @ffi.Float()
  external double processingMicros;
}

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

typedef _GetGlobalNative = ffi.Pointer<ffi.Void> Function();
typedef _GetGlobalDart = ffi.Pointer<ffi.Void> Function();

typedef _SetIntNative = ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Int32);
typedef _SetIntDart = void Function(ffi.Pointer<ffi.Void>, int);

typedef _SetPoseNative = ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Float, ffi.Float);
typedef _SetPoseDart = void Function(ffi.Pointer<ffi.Void>, double, double);

typedef _VoidHandleNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _VoidHandleDart = void Function(ffi.Pointer<ffi.Void>);

typedef _GetTelemetryNative = ffi.Void Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<_NativeSpatialTelemetryStruct>,
);
typedef _GetTelemetryDart = void Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<_NativeSpatialTelemetryStruct>,
);

typedef _MallocNative = ffi.Pointer<ffi.Void> Function(ffi.IntPtr);
typedef _MallocDart = ffi.Pointer<ffi.Void> Function(int);

typedef _FreeNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _FreeDart = void Function(ffi.Pointer<ffi.Void>);

/// Zero-overhead `dart:ffi` controller for `libskift_spatial_dsp.so`.
///
/// Strictly lazy-loaded on first invocation (zero cold-start impact) and speaks
/// directly to the lock-free C++ atomics on the active Media3 audio engine.
class SpatialDspFfi {
  SpatialDspFfi._();
  static final SpatialDspFfi instance = SpatialDspFfi._();

  bool _attemptedLoad = false;
  bool _available = false;

  _GetGlobalDart? _getGlobal;
  _SetIntDart? _setMode;
  _SetIntDart? _setBypass;
  _SetPoseDart? _setHeadPose;
  _VoidHandleDart? _clearFirWav;
  _GetTelemetryDart? _getTelemetry;
  _MallocDart? _malloc;
  _FreeDart? _free;

  bool get isAvailable {
    _ensureLoaded();
    return _available;
  }

  void _ensureLoaded() {
    if (_attemptedLoad) return;
    _attemptedLoad = true;
    if (!Platform.isAndroid) return;
    try {
      final lib = ffi.DynamicLibrary.open('libskift_spatial_dsp.so');
      final proc = ffi.DynamicLibrary.process();
      _getGlobal = lib.lookupFunction<_GetGlobalNative, _GetGlobalDart>(
        'skift_spatial_get_global_instance',
      );
      _setMode = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'skift_spatial_set_mode',
      );
      _setBypass = lib.lookupFunction<_SetIntNative, _SetIntDart>(
        'skift_spatial_set_bypass',
      );
      _setHeadPose = lib.lookupFunction<_SetPoseNative, _SetPoseDart>(
        'skift_spatial_set_head_pose',
      );
      _clearFirWav = lib.lookupFunction<_VoidHandleNative, _VoidHandleDart>(
        'skift_spatial_clear_fir_wav',
      );
      _getTelemetry = lib.lookupFunction<_GetTelemetryNative, _GetTelemetryDart>(
        'skift_spatial_get_telemetry',
      );
      _malloc = proc.lookupFunction<_MallocNative, _MallocDart>('malloc');
      _free = proc.lookupFunction<_FreeNative, _FreeDart>('free');
      _available = true;
    } catch (_) {
      _available = false;
    }
  }

  static int modeIdFor(SpatialAudioService service) => switch (service) {
        SpatialAudioService.off => 0,
        SpatialAudioService.dolbyAtmos => 1,
        SpatialAudioService.dolbyResonance => 2,
        SpatialAudioService.diracLive => 3,
        SpatialAudioService.dtsX => 4,
        SpatialAudioService.meridian => 5,
        SpatialAudioService.thx => 6,
        SpatialAudioService.sony360Ra => 7,
        SpatialAudioService.appleSpatial => 8,
        SpatialAudioService.auro3d => 9,
        SpatialAudioService.imaxEnhanced => 10,
        SpatialAudioService.wavesNx => 11,
        SpatialAudioService.bbeSonic => 12,
      };

  ffi.Pointer<ffi.Void>? _activeHandle() {
    if (!isAvailable) return null;
    final h = _getGlobal?.call();
    if (h == null || h == ffi.nullptr) return null;
    return h;
  }

  bool setMode(SpatialAudioService service) {
    final h = _activeHandle();
    if (h == null) return false;
    _setMode!(h, modeIdFor(service));
    return true;
  }

  bool setBypass(bool bypassed) {
    final h = _activeHandle();
    if (h == null) return false;
    _setBypass!(h, bypassed ? 1 : 0);
    return true;
  }

  bool setHeadPose({required double yawDeg, required double pitchDeg}) {
    final h = _activeHandle();
    if (h == null) return false;
    _setHeadPose!(h, yawDeg, pitchDeg);
    return true;
  }

  bool clearFirWav() {
    final h = _activeHandle();
    if (h == null) return false;
    _clearFirWav!(h);
    return true;
  }

  SpatialDspTelemetry? readTelemetry() {
    final h = _activeHandle();
    if (h == null || _malloc == null || _free == null) return null;
    final raw = _malloc!(ffi.sizeOf<_NativeSpatialTelemetryStruct>());
    if (raw == ffi.nullptr) return null;
    try {
      final ptr = raw.cast<_NativeSpatialTelemetryStruct>();
      _getTelemetry!(h, ptr);
      final ref = ptr.ref;
      return SpatialDspTelemetry(
        activeMode: ref.activeMode,
        sampleRate: ref.sampleRate,
        inputChannels: ref.inputChannels,
        hardwareAtmosActive: ref.hardwareAtmosActive != 0,
        hardwarePassthrough: ref.hardwarePassthrough != 0,
        customFirLoaded: ref.customFirLoaded != 0,
        firTapCount: ref.firTapCount,
        mqaSyncDetected: ref.mqaSyncDetected != 0,
        crossfading: ref.crossfading != 0,
        coherenceEstimate: ref.coherenceEstimate,
        headYawDeg: ref.headYawDeg,
        headPitchDeg: ref.headPitchDeg,
        outputPeakDbfs: ref.outputPeakDbfs,
        processingMicros: ref.processingMicros,
      );
    } finally {
      _free!(raw);
    }
  }
}
