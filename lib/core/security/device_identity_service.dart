import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Immutable snapshot of hardware/OS-anchored device identity signals that
/// survive app data clearing and app reinstalls.
class HardwareDeviceIdentity {
  const HardwareDeviceIdentity({
    required this.platform,
    required this.canonicalDeviceUid,
    this.anchors = const <String>[],
  });

  final String platform;
  final String canonicalDeviceUid;
  final List<String> anchors;

  bool get isValid {
    final uid = canonicalDeviceUid.trim();
    return uid.length >= 6 && uid.length <= 128;
  }
}

/// Platform abstraction for reading hardware/OS-persistent device identity.
abstract class HardwareDeviceIdentitySource {
  Future<HardwareDeviceIdentity?> readHardwareIdentity();
}

/// Default production implementation backed by the native
/// `com.skift.app/device_identity` MethodChannel on Android, iOS, and Windows.
class MethodChannelHardwareDeviceIdentitySource
    implements HardwareDeviceIdentitySource {
  const MethodChannelHardwareDeviceIdentitySource({
    MethodChannel? channel,
  }) : _channel = channel ?? _defaultChannel;

  static const MethodChannel _defaultChannel =
      MethodChannel('com.skift.app/device_identity');

  final MethodChannel _channel;

  @override
  Future<HardwareDeviceIdentity?> readHardwareIdentity() async {
    if (kIsWeb) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>('getHardwareIdentity');
      if (raw is! Map) return null;
      final map = Map<String, dynamic>.from(raw);
      final platform = (map['platform'] ?? '').toString().trim().toLowerCase();

      final rawAnchors = map['anchors'];
      final anchors = <String>[];
      if (rawAnchors is List) {
        for (final entry in rawAnchors) {
          final clean = entry.toString().trim();
          if (clean.length >= 8 && clean.length <= 96 && !anchors.contains(clean)) {
            anchors.add(clean);
          }
        }
      }

      var canonical = (map['canonicalDeviceUid'] ?? '').toString().trim();
      if (canonical.isEmpty && platform == 'windows') {
        final machineGuid =
            (map['machineGuid'] ?? '').toString().trim().toLowerCase();
        if (machineGuid.length >= 8) {
          canonical = deriveWindowsDeviceUid(machineGuid);
          final winAnchor = deriveWindowsAnchor(machineGuid);
          if (!anchors.contains(winAnchor)) {
            anchors.add(winAnchor);
          }
        }
      }

      if (canonical.length < 6 || canonical.length > 128) {
        return null;
      }

      return HardwareDeviceIdentity(
        platform: platform.isEmpty ? 'unknown' : platform,
        canonicalDeviceUid: canonical,
        anchors: List<String>.unmodifiable(anchors),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Deterministically derives a Windows device UID from `MachineGuid`.
  static String deriveWindowsDeviceUid(String machineGuid) {
    final normalized = machineGuid.trim().toLowerCase();
    final digest = sha256
        .convert(utf8.encode('larrbi:windows:v1:guid=$normalized'))
        .toString();
    return 'lrb_win_${digest.substring(0, 32)}';
  }

  /// Deterministically derives a hashed Windows hardware anchor for server-side
  /// cross-anchor anti-abuse linking.
  static String deriveWindowsAnchor(String machineGuid) {
    final normalized = machineGuid.trim().toLowerCase();
    final digest = sha256
        .convert(utf8.encode('larrbi:anchor:win:v1:$normalized'))
        .toString();
    return 'win:${digest.substring(0, 32)}';
  }
}
