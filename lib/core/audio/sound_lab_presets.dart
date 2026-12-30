import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android owns live selection even while the Flutter UI is detached.
class SoundLabPresets {
  static const _channel = MethodChannel('com.skift.app/sound_lab_presets');
  static bool get native =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static void listen(
    void Function(String?)? callback, {
    VoidCallback? onReattach,
  }) {
    if (!native) return;
    _channel.setMethodCallHandler(
      callback == null
          ? null
          : (call) async {
              if (call.method == 'onReattach') onReattach?.call();
              if (call.method == 'onSelection' || call.method == 'onReattach') {
                callback(call.arguments as String?);
              }
            },
    );
  }

  static Future<void> send(
    String method, [
    Map<String, dynamic>? params,
  ]) async {
    if (!native) return;
    try {
      await _channel.invokeMethod<String>(method, params);
    } on MissingPluginException {
      // Headless Flutter tests have no Android playback service.
    } on PlatformException catch (e) {
      debugPrint('Preset operation $method failed ($e)');
    }
  }

  static Future<void> track(String? id) => send('track', {'id': id});

  /// A comparison must never count an unsupported or rejected preview as heard.
  static Future<bool> tryPreview(Map<String, dynamic> params) async {
    if (!native) return false;
    try {
      await _channel.invokeMethod<String>('preview', params);
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
