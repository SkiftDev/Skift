import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Live state snapshot pushed from the native Android video engine.
@immutable
class NativeVideoEngineSnapshot {
  const NativeVideoEngineSnapshot({
    this.textureId,
    this.videoId,
    this.isReady = false,
    this.isBuffering = false,
    this.firstFrameRendered = false,
    this.width = 0,
    this.height = 0,
    this.aspectRatio = 16 / 9,
    this.activeHeight = 0,
    this.availableHeights = const <int>[],
    this.mimeType = '',
    this.isHls = false,
    this.error,
  });

  final int? textureId;
  final String? videoId;
  final bool isReady;
  final bool isBuffering;
  final bool firstFrameRendered;
  final int width;
  final int height;
  final double aspectRatio;
  final int activeHeight;
  final List<int> availableHeights;
  final String mimeType;
  final bool isHls;
  final String? error;

  factory NativeVideoEngineSnapshot.fromMap(Map<Object?, Object?> raw) {
    final rawHeights = raw['availableHeights'];
    final heights = <int>[];
    if (rawHeights is List) {
      for (final item in rawHeights) {
        if (item is num && item.toInt() > 0) {
          heights.add(item.toInt());
        }
      }
    }
    final rawAspect = (raw['aspectRatio'] as num?)?.toDouble() ?? (16 / 9);
    final safeAspect = (rawAspect.isFinite && rawAspect >= 0.5 && rawAspect <= 3.0)
        ? rawAspect
        : (16 / 9);

    return NativeVideoEngineSnapshot(
      textureId: (raw['textureId'] as num?)?.toInt(),
      videoId: raw['videoId'] as String?,
      isReady: raw['isReady'] == true,
      isBuffering: raw['isBuffering'] == true,
      firstFrameRendered: raw['firstFrameRendered'] == true,
      width: (raw['width'] as num?)?.toInt() ?? 0,
      height: (raw['height'] as num?)?.toInt() ?? 0,
      aspectRatio: safeAspect,
      activeHeight: (raw['activeHeight'] as num?)?.toInt() ?? 0,
      availableHeights: heights,
      mimeType: (raw['mimeType'] as String?) ?? '',
      isHls: raw['isHls'] == true,
      error: raw['error'] as String?,
    );
  }
}

/// Bridge to the native Android Media3 ExoPlayer video-only engine rendered
/// directly into a Flutter GPU surface texture.
class NativeVideoEngineBridge {
  static const MethodChannel _method =
      MethodChannel('com.skift.app/native_video_engine');
  static const EventChannel _events =
      EventChannel('com.skift.app/native_video_engine/events');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Stream<NativeVideoEngineSnapshot>? _eventStream;

  Stream<NativeVideoEngineSnapshot> get events {
    return _eventStream ??= _events.receiveBroadcastStream().map((dynamic raw) {
      if (raw is Map) {
        return NativeVideoEngineSnapshot.fromMap(raw);
      }
      return const NativeVideoEngineSnapshot();
    });
  }

  Future<int?> load({
    required String videoId,
    required int maxHeight,
    required int positionMs,
    required bool isPlaying,
    required double speed,
    bool bypassCache = false,
  }) async {
    final id = await _method.invokeMethod<num>('load', <String, Object?>{
      'videoId': videoId,
      'maxHeight': maxHeight,
      'positionMs': positionMs,
      'isPlaying': isPlaying,
      'speed': speed,
      'bypassCache': bypassCache,
    });
    return id?.toInt();
  }

  Future<void> setQuality(int maxHeight) async {
    await _method.invokeMethod<void>('setQuality', <String, Object?>{
      'maxHeight': maxHeight,
    });
  }

  Future<void> syncClock({
    required int positionMs,
    required bool isPlaying,
    required double speed,
    bool forceSeek = false,
  }) async {
    await _method.invokeMethod<void>('syncClock', <String, Object?>{
      'positionMs': positionMs,
      'isPlaying': isPlaying,
      'speed': speed,
      'forceSeek': forceSeek,
    });
  }

  Future<void> pause() async {
    await _method.invokeMethod<void>('pause');
  }

  Future<void> unload({bool release = false}) async {
    await _method.invokeMethod<void>('unload', <String, Object?>{
      'release': release,
    });
  }

  Future<void> setForeground(bool foreground) async {
    await _method.invokeMethod<void>('setForeground', <String, Object?>{
      'foreground': foreground,
    });
  }
}
