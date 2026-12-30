import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kInitialPermissionsPromptedKey =
    'skift_initial_permissions_prompted_v1';

/// Platform target kind used by [AppStartupPermissionsService] (injectable for tests).
enum StartupPermissionPlatform {
  android,
  ios,
  other,
}

typedef PermissionStatusGetter = Future<PermissionStatus> Function(
  Permission permission,
);
typedef PermissionRequester = Future<PermissionStatus> Function(
  Permission permission,
);

/// Result of the one-time first-launch permission prompt.
class StartupPermissionsResult {
  const StartupPermissionsResult({
    required this.prompted,
    required this.notificationGranted,
    required this.storageGranted,
  });

  final bool prompted;
  final bool notificationGranted;
  final bool storageGranted;
}

/// Requests Skift's essential runtime permissions (Notifications + Audio/Storage)
/// once on the user's first open of the app so playback controls and Local Music
/// Vault scanning work out-of-the-box without waiting for feature-level prompts.
class AppStartupPermissionsService {
  AppStartupPermissionsService({
    StartupPermissionPlatform? platformOverride,
    PermissionStatusGetter? getStatus,
    PermissionRequester? requestPermission,
  })  : _platformOverride = platformOverride,
        _getStatus = getStatus ?? _defaultGetStatus,
        _requestPermission = requestPermission ?? _defaultRequestPermission;

  final StartupPermissionPlatform? _platformOverride;
  final PermissionStatusGetter _getStatus;
  final PermissionRequester _requestPermission;

  bool _inFlight = false;

  static Future<PermissionStatus> _defaultGetStatus(Permission p) => p.status;
  static Future<PermissionStatus> _defaultRequestPermission(Permission p) =>
      p.request();

  StartupPermissionPlatform _detectPlatform() {
    if (_platformOverride != null) return _platformOverride;
    if (kIsWeb) return StartupPermissionPlatform.other;
    if (Platform.isAndroid) return StartupPermissionPlatform.android;
    if (Platform.isIOS) return StartupPermissionPlatform.ios;
    return StartupPermissionPlatform.other;
  }

  /// Requests notification and audio/storage permissions sequentially on the
  /// very first launch of the app on mobile platforms. Subsequent launches are
  /// no-ops (feature-level fallbacks still handle manual re-requests if denied).
  Future<StartupPermissionsResult> requestOnFirstLaunch() async {
    if (_inFlight) {
      return const StartupPermissionsResult(
        prompted: false,
        notificationGranted: false,
        storageGranted: false,
      );
    }

    final platform = _detectPlatform();
    if (platform == StartupPermissionPlatform.other) {
      return const StartupPermissionsResult(
        prompted: false,
        notificationGranted: true,
        storageGranted: true,
      );
    }

    _inFlight = true;
    try {
      SharedPreferences? prefs;
      try {
        prefs = await SharedPreferences.getInstance();
        if (prefs.getBool(kInitialPermissionsPromptedKey) == true) {
          return const StartupPermissionsResult(
            prompted: false,
            notificationGranted: false,
            storageGranted: false,
          );
        }
      } catch (_) {
        // Proceed cleanly if SharedPreferences is unavailable.
      }

      var notificationGranted = false;
      var storageGranted = true;

      // 1. Notifications (Android 13+ POST_NOTIFICATIONS & iOS lockscreen/media alerts)
      try {
        var notifStatus = await _getStatus(Permission.notification);
        if (!notifStatus.isGranted) {
          notifStatus = await _requestPermission(Permission.notification);
        }
        notificationGranted = notifStatus.isGranted;
      } catch (_) {
        // Ignore on OS versions or environments where notification permission isn't applicable.
      }

      // 2. Local Audio / Storage (Android 13+ READ_MEDIA_AUDIO, Android <=12 READ_EXTERNAL_STORAGE)
      if (platform == StartupPermissionPlatform.android) {
        storageGranted = false;
        try {
          var audioStatus = await _getStatus(Permission.audio);
          if (audioStatus.isGranted) {
            storageGranted = true;
          } else {
            var legacyStatus = await _getStatus(Permission.storage);
            if (legacyStatus.isGranted) {
              storageGranted = true;
            } else {
              audioStatus = await _requestPermission(Permission.audio);
              if (audioStatus.isGranted) {
                storageGranted = true;
              } else {
                legacyStatus = await _requestPermission(Permission.storage);
                storageGranted = legacyStatus.isGranted;
              }
            }
          }
        } catch (_) {
          // Non-fatal in headless tests or restricted environments.
        }
      }

      try {
        await prefs?.setBool(kInitialPermissionsPromptedKey, true);
      } catch (_) {}

      return StartupPermissionsResult(
        prompted: true,
        notificationGranted: notificationGranted,
        storageGranted: storageGranted,
      );
    } finally {
      _inFlight = false;
    }
  }
}
