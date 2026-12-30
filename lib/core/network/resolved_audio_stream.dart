/// Direct upstream audio stream resolved on-device across YouTube Music,
/// SoundCloud, and Levyra DeepSound lossless/HQ providers (Monochrome FLAC,
/// Tidal Hi-Res/FLAC, Arcod Qobuz FLAC, Kuwo FLAC, JioSaavn 320k AAC).
class ResolvedAudioStream {
  const ResolvedAudioStream({
    required this.url,
    required this.mimeType,
    required this.codec,
    required this.source,
    this.id = '',
    this.providerId = '',
    this.providerLabel = '',
    this.container = '',
    this.headers = const {},
    this.bitrateKbps = 0,
    this.sampleRateHz = 0,
    this.bitDepth = 0,
    this.channels = 2,
    this.durationSec = 0,
    this.contentLength = 0,
    this.isLossless = false,
    this.isHiRes = false,
    this.isSpatial = false,
    this.spatialFormat = '',
    this.tier = 'high',
    this.isPreview = false,
    this.expiresAtEpochSec = 0,
    this.loudnessDb,
  });

  final String url;
  final String mimeType;
  final String codec;
  final String source;
  final String id;
  final String providerId;
  final String providerLabel;
  final String container;
  final Map<String, String> headers;
  final int bitrateKbps;
  final int sampleRateHz;
  final int bitDepth;
  final int channels;
  final int durationSec;
  final int contentLength;
  final bool isLossless;
  final bool isHiRes;
  final bool isSpatial;
  final String spatialFormat;
  final String tier;
  final bool isPreview;
  final int expiresAtEpochSec;
  final double? loudnessDb;

  bool get isExpired {
    if (expiresAtEpochSec <= 0) return false;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return nowSec >= expiresAtEpochSec;
  }

  /// True when this stream comes from a non-YouTube lossless/HQ provider
  /// (Monochrome, Tidal, Arcod/Qobuz, Kuwo, or JioSaavn).
  bool get isNonYoutubeProvider {
    final pid = resolvedProviderId;
    return pid.startsWith('addon:') ||
        pid == 'monochrome' ||
        pid == 'tidal' ||
        pid == 'arcod' ||
        pid == 'kuwo' ||
        pid == 'jiosaavn';
  }

  String get resolvedProviderId {
    if (providerId.isNotEmpty) return providerId;
    final s = source.toLowerCase();
    if (s.contains('monochrome')) return 'monochrome';
    if (s.contains('tidal')) return 'tidal';
    if (s.contains('arcod') || s.contains('qobuz')) return 'arcod';
    if (s.contains('kuwo')) return 'kuwo';
    if (s.contains('jiosaavn')) return 'jiosaavn';
    if (s.contains('soundcloud')) return 'soundcloud';
    return 'youtube';
  }

  String get resolvedProviderLabel {
    if (isNonYoutubeProvider) {
      return switch (resolvedProviderId) {
        'monochrome' => isHiRes ? 'MC Hi-Res' : 'MC FLAC',
        'tidal' => isHiRes ? 'TD Hi-Res' : 'TD FLAC',
        'arcod' => isHiRes ? 'QB Hi-Res' : 'QB FLAC',
        'kuwo' => isHiRes ? 'KW Hi-Res' : 'KW FLAC',
        'jiosaavn' => 'JS 320k',
        _ => shortProviderName,
      };
    }
    if (providerLabel.isNotEmpty) return providerLabel;
    return switch (resolvedProviderId) {
      'soundcloud' => 'SoundCloud',
      _ => 'YouTube Music',
    };
  }

  String get shortProviderName {
    final pid = resolvedProviderId;
    if (pid.startsWith('addon:')) {
      if (providerLabel.trim().isNotEmpty) return providerLabel.trim();
      return pid.substring('addon:'.length);
    }
    return switch (pid) {
      'monochrome' => 'MC',
      'tidal' => 'TD',
      'arcod' => 'QB',
      'kuwo' => 'KW',
      'jiosaavn' => 'JS',
      'soundcloud' => 'SoundCloud',
      _ => 'YouTube',
    };
  }

  String get resolvedContainer {
    if (container.isNotEmpty) return container;
    final m = mimeType.toLowerCase();
    if (m.contains('flac') || isLossless) return 'FLAC';
    if (m.contains('webm')) return 'WEBM';
    if (m.contains('mp4') || m.contains('m4a')) return 'M4A';
    if (m.contains('mpeg') || m.contains('mp3')) return 'MP3';
    if (m.contains('ogg')) return 'OGG';
    return codec.toUpperCase();
  }

  String get sampleRateKhzLabel {
    if (sampleRateHz <= 0) return '';
    final khz = sampleRateHz / 1000.0;
    if ((khz - khz.roundToDouble()).abs() < 0.05) {
      return '${khz.round()}kHz';
    }
    return '${khz.toStringAsFixed(1)}kHz';
  }

  String get compactBadge {
    if (isSpatial) {
      return spatialFormat.isNotEmpty ? spatialFormat.toUpperCase() : 'ATMOS';
    }
    if (isHiRes) return 'HI-RES';
    if (isLossless) return 'FLAC';
    if (resolvedProviderId == 'jiosaavn' && bitrateKbps >= 256) return '320K';
    final upper = codec.toUpperCase();
    if (upper.contains('OPUS')) return 'OPUS';
    if (upper.contains('AAC')) return 'AAC';
    if (upper.contains('MP3')) return 'MP3';
    return upper.isEmpty ? 'AUDIO' : upper;
  }

  String get specSummary {
    final parts = <String>[compactBadge];
    if (isSpatial) {
      if (bitrateKbps > 0) parts.add('${bitrateKbps}k');
      if (sampleRateKhzLabel.isNotEmpty) parts.add(sampleRateKhzLabel);
    } else if (isLossless) {
      if (bitDepth > 0) parts.add('$bitDepth-bit');
      if (sampleRateKhzLabel.isNotEmpty) parts.add(sampleRateKhzLabel);
      if (bitrateKbps > 0) parts.add('${bitrateKbps}k');
    } else {
      if (bitrateKbps > 0) parts.add('${bitrateKbps}k');
      if (sampleRateKhzLabel.isNotEmpty) parts.add(sampleRateKhzLabel);
    }
    return parts.join(' · ');
  }

  String get detailMetricsLine {
    final parts = <String>[];
    if (bitrateKbps > 0) parts.add('${bitrateKbps}k');
    if (sampleRateKhzLabel.isNotEmpty) parts.add(sampleRateKhzLabel);
    if (bitDepth > 0) parts.add('$bitDepth-bit');
    return parts.join(' · ');
  }

  String get formattedFileSize {
    if (contentLength <= 0) return '';
    final mb = contentLength / (1024 * 1024);
    if (mb >= 10) return '${mb.toStringAsFixed(0)} MB';
    return '${mb.toStringAsFixed(1)} MB';
  }

  String get telemetrySourceLabel {
    if (isNonYoutubeProvider) {
      return '$specSummary · $shortProviderName';
    }
    return '$specSummary · YouTube';
  }

  String get stableId {
    if (id.isNotEmpty) return id;
    return '$resolvedProviderId:${codec.toLowerCase()}:$bitrateKbps:$sampleRateHz';
  }
}
