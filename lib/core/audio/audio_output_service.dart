import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AudioOutputDeviceKind {
  speaker,
  bluetooth,
  usb,
  wired,
  hdmi,
  other;

  static AudioOutputDeviceKind fromWire(String? raw) {
    switch (raw?.toLowerCase()) {
      case 'bluetooth':
        return AudioOutputDeviceKind.bluetooth;
      case 'usb':
        return AudioOutputDeviceKind.usb;
      case 'wired':
        return AudioOutputDeviceKind.wired;
      case 'hdmi':
        return AudioOutputDeviceKind.hdmi;
      case 'speaker':
        return AudioOutputDeviceKind.speaker;
      default:
        return AudioOutputDeviceKind.other;
    }
  }
}

class AudioOutputDevice {
  const AudioOutputDevice({
    required this.id,
    required this.name,
    this.subtitle = '',
    required this.kind,
    this.isActive = false,
    this.isExternal = false,
    this.maxSampleRateHz = 0,
    this.address = '',
    this.presetKey,
  });

  final int id;
  final String name;
  final String subtitle;
  final AudioOutputDeviceKind kind;
  final bool isActive;
  final bool isExternal;
  final int maxSampleRateHz;
  final String address;
  final String? presetKey;

  factory AudioOutputDevice.fromMap(Map<Object?, Object?> raw) {
    return AudioOutputDevice(
      id: (raw['id'] as num?)?.toInt() ?? 0,
      name: (raw['name'] as String?)?.trim().isNotEmpty == true
          ? (raw['name'] as String).trim()
          : 'This phone',
      subtitle: (raw['subtitle'] as String?)?.trim() ?? '',
      kind: AudioOutputDeviceKind.fromWire(raw['kind'] as String?),
      isActive: raw['isActive'] == true,
      isExternal: raw['isExternal'] == true,
      maxSampleRateHz: (raw['maxSampleRateHz'] as num?)?.toInt() ?? 0,
      address: (raw['address'] as String?)?.trim() ?? '',
      presetKey: raw['presetKey'] as String?,
    );
  }

  AudioOutputDevice copyWith({
    bool? isActive,
  }) {
    return AudioOutputDevice(
      id: id,
      name: name,
      subtitle: subtitle,
      kind: kind,
      isActive: isActive ?? this.isActive,
      isExternal: isExternal,
      maxSampleRateHz: maxSampleRateHz,
      address: address,
      presetKey: presetKey,
    );
  }
}

class AudioOutputState {
  const AudioOutputState({
    this.devices = const [defaultPhoneDevice],
    this.activeDeviceId = 0,
    this.volume = 0.7,
    this.preciseVolumeEnabled = false,
    this.preciseVolumePercent = 70,
    this.systemVolumeSteps = 15,
    this.hardwareVolumeEventSeq = 0,
    this.isSupported = false,
    this.isRefreshing = false,
  });

  static const AudioOutputDevice defaultPhoneDevice = AudioOutputDevice(
    id: 0,
    name: 'This phone',
    subtitle: 'Phone speaker',
    kind: AudioOutputDeviceKind.speaker,
    isActive: true,
    isExternal: false,
  );

  final List<AudioOutputDevice> devices;
  final int? activeDeviceId;
  final double volume;
  final bool preciseVolumeEnabled;
  final int preciseVolumePercent;
  final int systemVolumeSteps;
  final int hardwareVolumeEventSeq;
  final bool isSupported;
  final bool isRefreshing;

  int get displayVolumePercent => preciseVolumeEnabled
      ? preciseVolumePercent.clamp(0, 100)
      : (volume * 100).round().clamp(0, 100);

  int get systemStepJumpPercent =>
      (100 / (systemVolumeSteps > 0 ? systemVolumeSteps : 15)).round().clamp(1, 25);

  AudioOutputDevice get activeDevice {
    for (final d in devices) {
      if (d.isActive) return d;
    }
    if (activeDeviceId != null) {
      for (final d in devices) {
        if (d.id == activeDeviceId) return d;
      }
    }
    return devices.isNotEmpty ? devices.first : defaultPhoneDevice;
  }

  bool get isExternalActive => activeDevice.isExternal;

  String get activeDeviceName => activeDevice.name;

  factory AudioOutputState.fromPayload(Map<Object?, Object?> payload) {
    final rawDevices = payload['devices'];
    final parsedDevices = <AudioOutputDevice>[];
    if (rawDevices is List) {
      for (final item in rawDevices) {
        if (item is Map) {
          parsedDevices.add(AudioOutputDevice.fromMap(item));
        }
      }
    }
    final devices = parsedDevices.isNotEmpty
        ? List<AudioOutputDevice>.unmodifiable(parsedDevices)
        : const [defaultPhoneDevice];
    final activeId = (payload['activeDeviceId'] as num?)?.toInt() ??
        devices.firstWhere((d) => d.isActive, orElse: () => devices.first).id;
    final rawVol = (payload['volume'] as num?)?.toDouble();
    final clampedVol = rawVol != null ? rawVol.clamp(0.0, 1.0) : 0.7;
    final preciseEnabled = payload['preciseVolumeEnabled'] == true;
    final precisePercent =
        (payload['preciseVolumePercent'] as num?)?.toInt() ??
            (clampedVol * 100).round();
    final hwSteps = (payload['systemVolumeSteps'] as num?)?.toInt() ?? 15;
    final hwEventSeq =
        (payload['hardwareVolumeEventSeq'] as num?)?.toInt() ?? 0;
    return AudioOutputState(
      devices: devices,
      activeDeviceId: activeId,
      volume: clampedVol,
      preciseVolumeEnabled: preciseEnabled,
      preciseVolumePercent: precisePercent.clamp(0, 100),
      systemVolumeSteps: hwSteps > 0 ? hwSteps : 15,
      hardwareVolumeEventSeq: hwEventSeq,
      isSupported: payload['supported'] == true,
      isRefreshing: false,
    );
  }

  AudioOutputState copyWith({
    List<AudioOutputDevice>? devices,
    int? activeDeviceId,
    double? volume,
    bool? preciseVolumeEnabled,
    int? preciseVolumePercent,
    int? systemVolumeSteps,
    int? hardwareVolumeEventSeq,
    bool? isSupported,
    bool? isRefreshing,
  }) {
    return AudioOutputState(
      devices: devices ?? this.devices,
      activeDeviceId: activeDeviceId ?? this.activeDeviceId,
      volume: volume ?? this.volume,
      preciseVolumeEnabled: preciseVolumeEnabled ?? this.preciseVolumeEnabled,
      preciseVolumePercent: preciseVolumePercent ?? this.preciseVolumePercent,
      systemVolumeSteps: systemVolumeSteps ?? this.systemVolumeSteps,
      hardwareVolumeEventSeq:
          hardwareVolumeEventSeq ?? this.hardwareVolumeEventSeq,
      isSupported: isSupported ?? this.isSupported,
      isRefreshing: isRefreshing ?? this.isRefreshing,
    );
  }
}

class AudioOutputNotifier extends StateNotifier<AudioOutputState> {
  AudioOutputNotifier({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    bool enablePlatformBridge = true,
  })  : _methodChannel = methodChannel ??
            const MethodChannel('com.skift.app/audio_output'),
        _eventChannel = eventChannel ??
            const EventChannel('com.skift.app/audio_output_events'),
        _enablePlatformBridge = enablePlatformBridge,
        super(const AudioOutputState()) {
    if (_enablePlatformBridge && !kIsWeb) {
      _startListening();
      unawaited(refresh());
    }
  }

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final bool _enablePlatformBridge;
  StreamSubscription<dynamic>? _eventSub;

  void _startListening() {
    try {
      _eventSub = _eventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (!mounted) return;
          if (event is Map) {
            state = AudioOutputState.fromPayload(event).copyWith(
              isRefreshing: state.isRefreshing,
            );
          }
        },
        onError: (_) {
          // Graceful no-op on platforms without native audio output bridge.
        },
      );
    } catch (_) {
      // Safe fallback in unit tests or unsupported platforms.
    }
  }

  Future<void> refresh({bool userInitiated = false}) async {
    if (state.isRefreshing) return;
    if (mounted) {
      state = state.copyWith(isRefreshing: true);
    }
    final startedAt = DateTime.now();
    AudioOutputState? nextState;

    if (_enablePlatformBridge && !kIsWeb) {
      try {
        Object? result;
        try {
          result = await _methodChannel.invokeMethod<Object?>(
            userInitiated ? 'refresh' : 'getState',
          );
        } on MissingPluginException {
          if (userInitiated) {
            result = await _methodChannel.invokeMethod<Object?>('getState');
          }
        }
        if (!mounted) return;
        if (result is Map) {
          nextState = AudioOutputState.fromPayload(result);
        }
      } on MissingPluginException {
        // Desktop / test environment without Android native plugin.
      } on PlatformException {
        // Non-fatal platform query failure.
      } catch (_) {
        // Ignore unexpected platform errors cleanly.
      }
    }

    if (userInitiated) {
      final elapsedMs = DateTime.now().difference(startedAt).inMilliseconds;
      const minVisualMs = 420;
      if (elapsedMs < minVisualMs) {
        await Future<void>.delayed(Duration(milliseconds: minVisualMs - elapsedMs));
      }
    }

    if (!mounted) return;
    if (nextState != null) {
      state = nextState.copyWith(isRefreshing: false);
    } else {
      state = state.copyWith(isRefreshing: false);
    }
  }

  Future<bool> selectDevice(AudioOutputDevice device) async {
    if (!_enablePlatformBridge || kIsWeb) {
      final updated = state.devices
          .map((d) => d.copyWith(isActive: d.id == device.id))
          .toList(growable: false);
      state = state.copyWith(
        devices: updated,
        activeDeviceId: device.id,
      );
      return true;
    }
    try {
      final result = await _methodChannel.invokeMethod<Object?>(
        'selectDevice',
        <String, Object?>{'id': device.id},
      );
      if (!mounted) return false;
      if (result is Map) {
        final rawState = result['state'];
        if (rawState is Map) {
          state = AudioOutputState.fromPayload(rawState);
        }
        return result['ok'] == true;
      }
    } catch (_) {
      // Non-fatal fallback.
    }
    return false;
  }

  Future<void> setVolume(double normalized) async {
    final clamped = normalized.clamp(0.0, 1.0);
    final pct = (clamped * 100).round().clamp(0, 100);
    state = state.copyWith(
      volume: state.preciseVolumeEnabled ? pct / 100.0 : clamped,
      preciseVolumePercent: pct,
    );
    if (!_enablePlatformBridge || kIsWeb) return;
    try {
      await _methodChannel.invokeMethod<Object?>(
        'setVolume',
        <String, Object?>{'volume': state.preciseVolumeEnabled ? pct / 100.0 : clamped},
      );
    } catch (_) {}
  }

  Future<void> setPreciseVolumeEnabled(bool enabled) async {
    final currentPct = (state.volume * 100).round().clamp(0, 100);
    state = state.copyWith(
      preciseVolumeEnabled: enabled,
      preciseVolumePercent: currentPct,
    );
    if (!_enablePlatformBridge || kIsWeb) return;
    try {
      final result = await _methodChannel.invokeMethod<Object?>(
        'setPreciseVolumeEnabled',
        <String, Object?>{'enabled': enabled},
      );
      if (!mounted) return;
      if (result is Map) {
        state = AudioOutputState.fromPayload(result);
      }
    } catch (_) {}
  }

  Future<void> stepPreciseVolume(int delta) async {
    if (delta == 0) return;
    final nextPct = (state.displayVolumePercent + delta).clamp(0, 100);
    state = state.copyWith(
      volume: nextPct / 100.0,
      preciseVolumePercent: nextPct,
    );
    if (!_enablePlatformBridge || kIsWeb) return;
    try {
      final result = await _methodChannel.invokeMethod<Object?>(
        'stepPreciseVolume',
        <String, Object?>{'delta': delta},
      );
      if (!mounted) return;
      if (result is Map) {
        state = AudioOutputState.fromPayload(result);
      }
    } catch (_) {}
  }

  Future<bool> openSystemOutputSwitcher() async {
    if (!_enablePlatformBridge || kIsWeb) return false;
    try {
      final res = await _methodChannel
          .invokeMethod<Object?>('openSystemOutputSwitcher');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openBluetoothSettings() async {
    if (!_enablePlatformBridge || kIsWeb) return false;
    try {
      final res =
          await _methodChannel.invokeMethod<Object?>('openBluetoothSettings');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }
}

final audioOutputProvider =
    StateNotifierProvider<AudioOutputNotifier, AudioOutputState>(
  (ref) => AudioOutputNotifier(),
);
