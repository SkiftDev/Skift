import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/audio_fx_state.dart';
import 'skift_sound_lab_dsp.dart';
import 'skift_eq_codec.dart';

/// System-wide Android EQ engine routing mode.
enum SystemEqEngineMode {
  globalMix('global_mix', 'Global Output Mix'),
  sessions('sessions', 'Known Players');

  const SystemEqEngineMode(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static SystemEqEngineMode fromWire(String? raw) {
    return raw == 'sessions'
        ? SystemEqEngineMode.sessions
        : SystemEqEngineMode.globalMix;
  }
}

/// External Android app tracked by the System-Wide Equalizer session listener.
class TrackedExternalApp {
  const TrackedExternalApp({
    required this.packageName,
    required this.appName,
    this.iconBase64,
    this.activeSessionId,
    this.isActive = false,
    this.enabled = true,
  });

  final String packageName;
  final String appName;
  final String? iconBase64;
  final int? activeSessionId;
  final bool isActive;
  final bool enabled;

  factory TrackedExternalApp.fromMap(Map<Object?, Object?> raw) {
    final iconRaw = raw['iconBase64'] as String?;
    return TrackedExternalApp(
      packageName: (raw['packageName'] ?? '').toString(),
      appName: (raw['appName'] ?? raw['packageName'] ?? 'Unknown App').toString(),
      iconBase64: iconRaw != null && iconRaw.isNotEmpty ? iconRaw : null,
      activeSessionId: (raw['activeSessionId'] as num?)?.toInt(),
      isActive: raw['isActive'] == true,
      enabled: raw['enabled'] != false,
    );
  }
}

/// Live state snapshot of the free Android System-Wide Multi-App Equalizer.
class SystemEqualizerState {
  const SystemEqualizerState({
    this.supported = false,
    this.apiLevel = 0,
    this.usesDynamicsProcessing = false,
    this.rootDspInstalled = false,
    this.xposedModuleActive = false,
    this.xposedVerified = false,
    this.rootDspReady = false,
    this.rootDspActive = false,
    this.varispeedHookActive = false,
    this.varispeedHookApps = const <String>[],
    this.enabled = false,
    this.mode = SystemEqEngineMode.globalMix,
    this.attachedCount = 0,
    this.globalMixAttached = false,
    this.suspendedForInternalPlayback = false,
    this.hasDumpPermission = false,
    this.preciseVolumeEnabled = false,
    this.preciseVolumePercent = 50,
    this.preciseFineGainDb = 0.0,
    this.systemVolumeSteps = 15,
    this.knownApps = const <TrackedExternalApp>[],
    this.lastError,
  });

  final bool supported;
  final int apiLevel;
  final bool usesDynamicsProcessing;
  final bool rootDspInstalled;
  final bool xposedModuleActive;
  final bool xposedVerified;
  final bool rootDspReady;
  final bool rootDspActive;
  final bool varispeedHookActive;
  final List<String> varispeedHookApps;
  final bool enabled;
  final SystemEqEngineMode mode;
  final int attachedCount;
  final bool globalMixAttached;
  final bool suspendedForInternalPlayback;
  final bool hasDumpPermission;
  final bool preciseVolumeEnabled;
  final int preciseVolumePercent;
  final double preciseFineGainDb;
  final int systemVolumeSteps;
  final List<TrackedExternalApp> knownApps;
  final String? lastError;

  int get activeAppsCount => knownApps.where((a) => a.isActive).length;

  /// Number of required Root DSP setup steps currently detected (0..3):
  /// 1 = Vector/Xposed framework, 2 = AudioFlinger module, 3 = Skift enabled & scoped.
  int get completedRootSteps {
    var count = 0;
    if (xposedVerified) count++; // Framework + Vector active
    if (rootDspInstalled) count++; // liblarrbi_fx.so installed
    if (xposedModuleActive || varispeedHookActive) count++; // Module enabled & verified
    return count;
  }

  factory SystemEqualizerState.fromPayload(Map<Object?, Object?> raw) {
    final rawApps = raw['knownApps'];
    final apps = <TrackedExternalApp>[];
    if (rawApps is List) {
      for (final item in rawApps) {
        if (item is Map) {
          apps.add(TrackedExternalApp.fromMap(item));
        }
      }
    }
    final rawHookApps = raw['varispeedHookApps'];
    final hookApps = rawHookApps is List
        ? rawHookApps.map((e) => e.toString()).toList(growable: false)
        : const <String>[];
    final hwSteps = (raw['systemVolumeSteps'] as num?)?.toInt() ?? 15;
    return SystemEqualizerState(
      supported: raw['supported'] == true,
      apiLevel: (raw['apiLevel'] as num?)?.toInt() ?? 0,
      usesDynamicsProcessing: raw['usesDynamicsProcessing'] == true,
      rootDspInstalled: raw['rootDspInstalled'] == true,
      xposedModuleActive: raw['xposedModuleActive'] == true,
      xposedVerified: raw['xposedVerified'] == true,
      rootDspReady: raw['rootDspReady'] == true,
      rootDspActive: raw['rootDspActive'] == true,
      varispeedHookActive: raw['varispeedHookActive'] == true,
      varispeedHookApps: List<String>.unmodifiable(hookApps),
      enabled: raw['enabled'] == true,
      mode: SystemEqEngineMode.fromWire(raw['mode'] as String?),
      attachedCount: (raw['attachedCount'] as num?)?.toInt() ?? 0,
      globalMixAttached: raw['globalMixAttached'] == true,
      suspendedForInternalPlayback: raw['suspendedForInternalPlayback'] == true,
      hasDumpPermission: raw['hasDumpPermission'] == true,
      preciseVolumeEnabled: raw['preciseVolumeEnabled'] == true,
      preciseVolumePercent:
          ((raw['preciseVolumePercent'] as num?)?.toInt() ?? 50).clamp(0, 100),
      preciseFineGainDb:
          ((raw['preciseFineGainDb'] as num?)?.toDouble() ?? 0.0)
              .clamp(-60.0, 0.0),
      systemVolumeSteps: hwSteps > 0 ? hwSteps : 15,
      knownApps: List<TrackedExternalApp>.unmodifiable(apps),
      lastError: raw['lastError'] as String?,
    );
  }

  SystemEqualizerState copyWith({
    bool? supported,
    int? apiLevel,
    bool? usesDynamicsProcessing,
    bool? rootDspInstalled,
    bool? xposedModuleActive,
    bool? xposedVerified,
    bool? rootDspReady,
    bool? rootDspActive,
    bool? varispeedHookActive,
    List<String>? varispeedHookApps,
    bool? enabled,
    SystemEqEngineMode? mode,
    int? attachedCount,
    bool? globalMixAttached,
    bool? suspendedForInternalPlayback,
    bool? hasDumpPermission,
    bool? preciseVolumeEnabled,
    int? preciseVolumePercent,
    double? preciseFineGainDb,
    int? systemVolumeSteps,
    List<TrackedExternalApp>? knownApps,
    String? lastError,
    bool clearError = false,
  }) {
    return SystemEqualizerState(
      supported: supported ?? this.supported,
      apiLevel: apiLevel ?? this.apiLevel,
      usesDynamicsProcessing:
          usesDynamicsProcessing ?? this.usesDynamicsProcessing,
      rootDspInstalled: rootDspInstalled ?? this.rootDspInstalled,
      xposedModuleActive: xposedModuleActive ?? this.xposedModuleActive,
      xposedVerified: xposedVerified ?? this.xposedVerified,
      rootDspReady: rootDspReady ?? this.rootDspReady,
      rootDspActive: rootDspActive ?? this.rootDspActive,
      varispeedHookActive: varispeedHookActive ?? this.varispeedHookActive,
      varispeedHookApps: varispeedHookApps ?? this.varispeedHookApps,
      enabled: enabled ?? this.enabled,
      mode: mode ?? this.mode,
      attachedCount: attachedCount ?? this.attachedCount,
      globalMixAttached: globalMixAttached ?? this.globalMixAttached,
      suspendedForInternalPlayback:
          suspendedForInternalPlayback ?? this.suspendedForInternalPlayback,
      hasDumpPermission: hasDumpPermission ?? this.hasDumpPermission,
      preciseVolumeEnabled: preciseVolumeEnabled ?? this.preciseVolumeEnabled,
      preciseVolumePercent: preciseVolumePercent ?? this.preciseVolumePercent,
      preciseFineGainDb: preciseFineGainDb ?? this.preciseFineGainDb,
      systemVolumeSteps: systemVolumeSteps ?? this.systemVolumeSteps,
      knownApps: knownApps ?? this.knownApps,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Platform bridge & Riverpod notifier driving Android's free System-Wide
/// Equalizer (`com.skift.app/system_equalizer`).
class SystemEqualizerController extends StateNotifier<SystemEqualizerState> {
  SystemEqualizerController({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _methodChannel =
            methodChannel ?? const MethodChannel(methodChannelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName),
        super(const SystemEqualizerState()) {
    if (!kIsWeb) {
      _subscribe();
      unawaited(refresh());
    }
  }

  static const String methodChannelName = 'com.skift.app/system_equalizer';
  static const String eventChannelName =
      'com.skift.app/system_equalizer_events';
  static const String adbDumpGrantCommand =
      'adb shell pm grant com.skift.app android.permission.DUMP';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  StreamSubscription<dynamic>? _eventSub;

  void _subscribe() {
    try {
      _eventSub = _eventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (!mounted || event is! Map) return;
          state = SystemEqualizerState.fromPayload(event);
        },
        onError: (_) {},
      );
    } catch (_) {
      // Headless widget tests / unsupported desktop platforms.
    }
  }

  Future<void> refresh() async {
    if (kIsWeb) return;
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>('getState');
      if (mounted && raw is Map) {
        state = SystemEqualizerState.fromPayload(raw);
      }
    } on MissingPluginException {
      // Unsupported platform or test harness.
    } on PlatformException {
      // Safe no-op.
    }
  }

  Future<void> setEnabled(bool enabled) async {
    state = state.copyWith(enabled: enabled, clearError: true);
    if (kIsWeb) return;
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>(
        'setEnabled',
        <String, dynamic>{'enabled': enabled},
      );
      if (mounted && raw is Map) {
        state = SystemEqualizerState.fromPayload(raw);
      }
    } on MissingPluginException {
      // Keep optimistic state in unit/widget tests.
    } on PlatformException catch (e) {
      if (mounted) {
        state = state.copyWith(lastError: e.message);
      }
    }
  }

  Future<void> setMode(SystemEqEngineMode mode) async {
    state = state.copyWith(mode: mode, clearError: true);
    if (kIsWeb) return;
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>(
        'setMode',
        <String, dynamic>{'mode': mode.wireValue},
      );
      if (mounted && raw is Map) {
        state = SystemEqualizerState.fromPayload(raw);
      }
    } on MissingPluginException {
      // Keep optimistic state in tests.
    } on PlatformException catch (e) {
      if (mounted) {
        state = state.copyWith(lastError: e.message);
      }
    }
  }

  Future<void> setPackageEnabled(String packageName, bool enabled) async {
    final optimistic = state.knownApps
        .map(
          (a) => a.packageName == packageName
              ? TrackedExternalApp(
                  packageName: a.packageName,
                  appName: a.appName,
                  iconBase64: a.iconBase64,
                  activeSessionId: a.activeSessionId,
                  isActive: a.isActive,
                  enabled: enabled,
                )
              : a,
        )
        .toList(growable: false);
    state = state.copyWith(knownApps: optimistic);
    if (kIsWeb) return;
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>(
        'setPackageEnabled',
        <String, dynamic>{
          'packageName': packageName,
          'enabled': enabled,
        },
      );
      if (mounted && raw is Map) {
        state = SystemEqualizerState.fromPayload(raw);
      }
    } on MissingPluginException {
      // Safe no-op in tests.
    } on PlatformException {
      // Safe no-op.
    }
  }

  Future<void> setPreciseVolumeEnabled(bool enabled) async {
    state = state.copyWith(
      preciseVolumeEnabled: enabled,
      preciseFineGainDb: enabled ? state.preciseFineGainDb : 0.0,
    );
    if (kIsWeb) return;
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>(
        'setPreciseVolumeEnabled',
        <String, dynamic>{'enabled': enabled},
      );
      if (mounted && raw is Map) {
        state = SystemEqualizerState.fromPayload(raw);
      }
    } on MissingPluginException {
      // Keep optimistic state in unit/widget tests.
    } on PlatformException {
      // Safe no-op.
    }
  }

  Future<void> setPreciseVolumePercent(int percent) async {
    final clamped = percent.clamp(0, 100);
    state = state.copyWith(preciseVolumePercent: clamped);
    if (kIsWeb) return;
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>(
        'setPreciseVolumePercent',
        <String, dynamic>{'percent': clamped},
      );
      if (mounted && raw is Map) {
        state = SystemEqualizerState.fromPayload(raw);
      }
    } on MissingPluginException {
      // Keep optimistic state in unit/widget tests.
    } on PlatformException {
      // Safe no-op.
    }
  }

  Future<void> stepPreciseVolume(int delta) async {
    if (delta == 0) return;
    final next = (state.preciseVolumePercent + delta).clamp(0, 100);
    state = state.copyWith(preciseVolumePercent: next);
    if (kIsWeb) return;
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>(
        'stepPreciseVolume',
        <String, dynamic>{'delta': delta},
      );
      if (mounted && raw is Map) {
        state = SystemEqualizerState.fromPayload(raw);
      }
    } on MissingPluginException {
      // Keep optimistic state in unit/widget tests.
    } on PlatformException {
      // Safe no-op.
    }
  }

  Future<void> setInternalPlaybackActive(bool playing) async {
    if (kIsWeb) return;
    try {
      await _methodChannel.invokeMethod<dynamic>(
        'setInternalPlaybackActive',
        <String, dynamic>{'playing': playing},
      );
    } on MissingPluginException {
      // Safe no-op.
    } on PlatformException {
      // Safe no-op.
    }
  }

  /// Copies the bundled flashable APatch / Magisk / KernelSU Root DSP module
  /// ZIP into the device's public Downloads folder.
  Future<({bool success, String? displayPath, String? error})>
      downloadRootModuleZip() async {
    if (kIsWeb) {
      return (success: false, displayPath: null, error: 'Android only');
    }
    try {
      final raw =
          await _methodChannel.invokeMethod<dynamic>('downloadRootModuleZip');
      if (raw is Map) {
        return (
          success: raw['success'] == true,
          displayPath: raw['displayPath'] as String?,
          error: raw['error'] as String?,
        );
      }
      return (success: false, displayPath: null, error: 'Unexpected response');
    } on MissingPluginException {
      return (success: false, displayPath: null, error: 'Unsupported platform');
    } on PlatformException catch (e) {
      return (success: false, displayPath: null, error: e.message);
    }
  }

  /// Opens an HTTPS setup guide URL (e.g. Vector GitHub repo) in the system browser.
  Future<bool> openExternalUrl(String url) async {
    if (kIsWeb) return false;
    try {
      final ok = await _methodChannel.invokeMethod<dynamic>(
        'openExternalUrl',
        <String, dynamic>{'url': url},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Projects [fx] (Graphic 5/10/15/31, Parametric, Tone, AutoEQ, Preamp,
  /// Limiter) onto a 96-point high-resolution L/R frequency curve (plus 31-band
  /// fallback) for Android `DynamicsProcessing` AND streams the complete Sound
  /// Lab DSP state (including real-time Pitch Shift, 8D, Reverb, Delay, Tape,
  /// Stutter, Compressor, Drive) to the rooted `liblarrbi_fx.so` AudioFlinger
  /// module when installed.
  Future<void> syncFromFx(AudioFxState fx) async {
    if (kIsWeb) return;
    final bands31 = EqResponseMath.projectTo31BandGains(fx);
    final highRes = EqResponseMath.projectToHighResCurves(fx, pointCount: 96);
    final autoEqPreampDb =
        (fx.activeAutoEq?.preamp ?? 0.0).clamp(-24.0, 12.0);
    final combinedPreampDb =
        (fx.effectivePreampDb + autoEqPreampDb).clamp(-24.0, 15.0);
    final fullDsp = SkiftSoundLabDsp.serializeParams(
      fx,
      isLiveTrack: false,
    )
      ..['speed'] = fx.speed.clamp(0.5, 2.0)
      ..['pitch'] = fx.pitch.clamp(0.5, 2.0);
    try {
      await _methodChannel.invokeMethod<dynamic>(
        'updateParams',
        <String, dynamic>{
          'bands31': bands31,
          'curveFreqs': highRes.freqsHz,
          'curveGainsL': highRes.gainsL,
          'curveGainsR': highRes.gainsR,
          'hasChannelSplit': fx.hasChannelSplitEq,
          'preampDb': combinedPreampDb,
          'limiterEnabled': fx.limiterEnabled,
          'limiterThresholdDb': fx.limiterThresholdDb.clamp(-12.0, 0.0),
          'bypassed': fx.masterBypass,
          'fullDsp': fullDsp,
        },
      );
    } on MissingPluginException {
      // Safe no-op.
    } on PlatformException {
      // Safe no-op.
    }
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }
}

final systemEqualizerProvider =
    StateNotifierProvider<SystemEqualizerController, SystemEqualizerState>(
  (ref) => SystemEqualizerController(),
);

