import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Platform bridge syncing Now Playing metadata and transport controls with
/// Android's native `SkiftMusicWidgetProvider` home-screen widget.
class HomeWidgetBridge {
  HomeWidgetBridge();

  static const MethodChannel _channel =
      MethodChannel('com.skift.app/home_widget');

  bool _attached = false;

  bool get isSupportedPlatform => !kIsWeb && Platform.isAndroid;

  void attachActionHandler(void Function(String action) onAction) {
    if (!isSupportedPlatform || _attached) return;
    _attached = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'widgetAction') {
        final args = call.arguments;
        final action = args is Map ? (args['action'] ?? '').toString() : '';
        if (action.isNotEmpty) {
          onAction(action);
        }
      }
    });
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    _channel.setMethodCallHandler(null);
  }

  Future<void> updateWidget({
    required String title,
    required String artist,
    required String artworkUrl,
    required String localArtworkPath,
    required bool isPlaying,
    required String sourceLabel,
  }) async {
    if (!isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<bool>('updateWidget', <String, dynamic>{
        'title': title,
        'artist': artist,
        'artworkUrl': artworkUrl,
        'localArtworkPath': localArtworkPath,
        'isPlaying': isPlaying,
        'sourceLabel': sourceLabel,
      });
    } catch (_) {}
  }

  Future<bool> isPinSupported() async {
    if (!isSupportedPlatform) return false;
    try {
      return await _channel.invokeMethod<bool>('isPinSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPinWidget() async {
    if (!isSupportedPlatform) return false;
    try {
      return await _channel.invokeMethod<bool>('requestPinWidget') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<int> getActiveWidgetCount() async {
    if (!isSupportedPlatform) return 0;
    try {
      return await _channel.invokeMethod<int>('getActiveWidgetCount') ?? 0;
    } catch (_) {
      return 0;
    }
  }
}
