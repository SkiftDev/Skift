import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Tracks Android `Activity.onWindowFocusChanged(hasFocus)` so heavy visual
/// loops pause immediately when system overlays (e.g. MIUI/HyperOS Control
/// Center or Android Notification Shade) appear over a still-resumed Activity.
class AppWindowFocus {
  AppWindowFocus._() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _channel.setMethodCallHandler(_handleMethodCall);
    }
  }

  static final AppWindowFocus instance = AppWindowFocus._();

  static const MethodChannel _channel =
      MethodChannel('com.skift.app/window_focus');

  final ValueNotifier<bool> _hasFocus = ValueNotifier<bool>(true);

  ValueListenable<bool> get hasFocusListenable => _hasFocus;

  bool get hasFocus => _hasFocus.value;

  // Splash and Library can overlap when Library is the startup tab.
  static bool _splash = false;
  static bool _library = false;

  static Future<void> setSplashMotionActive(bool active) {
    if (_splash == active) return Future<void>.value();
    _splash = active;
    return _library ? Future<void>.value() : _requestMotionRate();
  }

  static Future<void> setLibraryMotionActive(bool active) {
    if (_library == active) return Future<void>.value();
    _library = active;
    return _splash ? Future<void>.value() : _requestMotionRate();
  }

  static Future<void> _requestMotionRate() async {
    final active = _splash || _library;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setLibraryMotionActive', active);
    } on MissingPluginException {
      // Widget tests and older Android hosts use the system refresh rate.
    } on PlatformException catch (error) {
      debugPrint('Window refresh rate request failed: $error');
    }
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'focusChanged') {
      final next = call.arguments == true;
      if (_hasFocus.value != next) {
        _hasFocus.value = next;
      }
    }
  }
}
