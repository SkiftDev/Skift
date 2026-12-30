/// Quality selector for YT Music-style Video Mode playback.
enum VideoQualityPreference {
  auto,
  p1080,
  p720,
  p480,
  p360;

  String get label => switch (this) {
        VideoQualityPreference.auto => 'Auto',
        VideoQualityPreference.p1080 => '1080p',
        VideoQualityPreference.p720 => '720p',
        VideoQualityPreference.p480 => '480p',
        VideoQualityPreference.p360 => '360p',
      };

  int get targetMaxHeight => switch (this) {
        VideoQualityPreference.auto => 720,
        VideoQualityPreference.p1080 => 1080,
        VideoQualityPreference.p720 => 720,
        VideoQualityPreference.p480 => 480,
        VideoQualityPreference.p360 => 360,
      };
}

/// Direct upstream video stream resolved on-device from YouTube InnerTube
/// (adaptive H.264/VP9 MP4, progressive muxed MP4, or HLS manifest) or alt
/// instances (Piped / Invidious).
class ResolvedVideoStream {
  const ResolvedVideoStream({
    required this.url,
    required this.mimeType,
    required this.codec,
    required this.source,
    this.itag = 0,
    this.width = 0,
    this.height = 0,
    this.fps = 30,
    this.bitrate = 0,
    this.contentLength = 0,
    this.qualityLabel = '',
    this.headers = const {},
    this.isVideoOnly = true,
    this.isHls = false,
    this.expiresAtEpochSec = 0,
  });

  final String url;
  final String mimeType;
  final String codec;
  final String source;
  final int itag;
  final int width;
  final int height;
  final int fps;
  final int bitrate;
  final int contentLength;
  final String qualityLabel;
  final Map<String, String> headers;
  final bool isVideoOnly;
  final bool isHls;
  final int expiresAtEpochSec;

  bool get isExpired {
    if (expiresAtEpochSec <= 0) return false;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return nowSec >= expiresAtEpochSec;
  }

  /// True for universally hardware-decoded H.264 (AVC1) MP4 or HLS streams.
  bool get isUniversalCodec {
    if (isHls) return true;
    final c = codec.toUpperCase();
    return c == 'AVC1' || c == 'H264' || c == 'MP4';
  }

  double get aspectRatio {
    if (width > 0 && height > 0) {
      final ratio = width / height;
      if (ratio >= 0.5 && ratio <= 3.0) return ratio;
    }
    return 16 / 9;
  }

  String get displayQuality {
    if (isHls) return 'Auto (HLS)';
    if (height > 0) {
      final suffix = fps >= 50 ? '60' : '';
      return '${height}p$suffix';
    }
    if (qualityLabel.isNotEmpty) return qualityLabel;
    return 'Video';
  }

  String get compactBadge {
    if (isHls) return 'HLS';
    if (height >= 1080) return '1080p';
    if (height >= 720) return '720p';
    if (height >= 480) return '480p';
    if (height >= 360) return '360p';
    if (height > 0) return '${height}p';
    return 'VIDEO';
  }
}

/// Complete resolved video payload for a track, including counterpart detection
/// (Song ATV -> Official Music Video OMV) matching YouTube Music app behavior.
class ResolvedVideoBundle {
  const ResolvedVideoBundle({
    required this.videoId,
    required this.streams,
    this.isCounterpart = false,
    this.videoTitle = '',
    this.durationSec = 0,
    this.expiresAtEpochSec = 0,
  });

  final String videoId;
  final List<ResolvedVideoStream> streams;
  final bool isCounterpart;
  final String videoTitle;
  final int durationSec;
  final int expiresAtEpochSec;

  bool get isValid {
    if (streams.isEmpty) return false;
    if (expiresAtEpochSec <= 0) return true;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return nowSec < expiresAtEpochSec;
  }

  /// Picks the best stream for the user's preferred quality, Data Saver flag,
  /// and live measured connection speed ([estimatedMbps]).
  ///
  /// Under [VideoQualityPreference.auto], adapts like YouTube Music so slow
  /// (< 5 Mbps) connections start almost instantaneously:
  /// - `< 3.0 Mbps` or Data Saver -> 360p
  /// - `3.0 .. 5.5 Mbps` or unmeasured -> 480p (crisp on mobile card, ~3-4x faster start than 720p)
  /// - `>= 5.5 Mbps` -> 720p
  ResolvedVideoStream? pickBestStream({
    VideoQualityPreference preference = VideoQualityPreference.auto,
    bool dataSaver = false,
    double? estimatedMbps,
  }) {
    if (streams.isEmpty) return null;

    int maxHeight;
    if (preference == VideoQualityPreference.auto) {
      if (dataSaver) {
        maxHeight = 360;
      } else if (estimatedMbps != null && estimatedMbps > 0) {
        if (estimatedMbps < 3.0) {
          maxHeight = 360;
        } else if (estimatedMbps < 5.5) {
          maxHeight = 480;
        } else {
          maxHeight = 720;
        }
      } else {
        // Default to 480p before bandwidth is proven > 5.5 Mbps so < 5 Mbps
        // networks never stall waiting for 720p/1080p buffers.
        maxHeight = 480;
      }
    } else {
      maxHeight = dataSaver
          ? (preference.targetMaxHeight < 480 ? preference.targetMaxHeight : 360)
          : preference.targetMaxHeight;
    }

    // Prefer universally hardware-accelerated H.264 MP4 streams first so
    // ExoPlayer, AVPlayer, and Web <video> decode cleanly without stutter.
    final directMp4 = streams
        .where((s) => !s.isHls && s.isUniversalCodec && s.height > 0)
        .toList();
    final directAll = streams.where((s) => !s.isHls && s.height > 0).toList();
    final hlsPool = streams.where((s) => s.isHls).toList();

    final pool = directMp4.isNotEmpty
        ? directMp4
        : (directAll.isNotEmpty ? directAll : hlsPool);
    if (pool.isEmpty) return streams.first;

    if (pool.every((s) => s.isHls)) {
      return pool.first;
    }

    // Highest resolution <= maxHeight (or lowest available if all exceed cap)
    final withinCap = pool.where((s) => s.height <= maxHeight).toList()
      ..sort((a, b) {
        final cmpH = b.height.compareTo(a.height);
        if (cmpH != 0) return cmpH;
        // Prefer video-only adaptive MP4 over muxed when audio comes from just_audio
        if (a.isVideoOnly != b.isVideoOnly) {
          return a.isVideoOnly ? -1 : 1;
        }
        return b.bitrate.compareTo(a.bitrate);
      });
    if (withinCap.isNotEmpty) return withinCap.first;

    final asc = List<ResolvedVideoStream>.from(pool)
      ..sort((a, b) => a.height.compareTo(b.height));
    return asc.first;
  }

  /// Lowest-bitrate direct H.264 stream (typically 360p) for rapid fallback on
  /// congested or < 2 Mbps mobile links.
  ResolvedVideoStream? pickSlowNetworkFallback() {
    final direct = streams
        .where((s) => !s.isHls && s.isUniversalCodec && s.height > 0)
        .toList()
      ..sort((a, b) {
        final cmpH = a.height.compareTo(b.height);
        if (cmpH != 0) return cmpH;
        return a.bitrate.compareTo(b.bitrate);
      });
    if (direct.isNotEmpty) return direct.first;
    return streams.isNotEmpty ? streams.last : null;
  }

  /// Distinct selectable height presets present in this bundle.
  List<VideoQualityPreference> get availablePreferences {
    final heights = streams
        .where((s) => !s.isHls && s.height > 0)
        .map((s) => s.height)
        .toSet();
    final out = <VideoQualityPreference>[VideoQualityPreference.auto];
    if (heights.any((h) => h >= 1000)) out.add(VideoQualityPreference.p1080);
    if (heights.any((h) => h >= 680 && h < 1000)) {
      out.add(VideoQualityPreference.p720);
    }
    if (heights.any((h) => h >= 440 && h < 680)) {
      out.add(VideoQualityPreference.p480);
    }
    if (heights.any((h) => h > 0 && h < 440)) {
      out.add(VideoQualityPreference.p360);
    }
    return out;
  }
}
