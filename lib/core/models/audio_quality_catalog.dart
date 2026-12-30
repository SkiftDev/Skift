import 'audio_fx_state.dart';
import '../network/resolved_audio_stream.dart';

/// Per-track snapshot of verified available audio streams across YouTube Music
/// and non-YouTube lossless / 320k HQ providers (Monochrome FLAC, Tidal
/// Hi-Res/FLAC, Arcod Qobuz FLAC, Kuwo FLAC, JioSaavn 320k AAC).
class TrackQualityBundle {
  const TrackQualityBundle({
    required this.trackId,
    required this.requestedQuality,
    required this.formats,
    this.activeFormat,
    this.losslessChecked = false,
    this.hq320Checked = false,
    this.matchedRequested = true,
    this.fallbackReason = '',
    this.checkedAtEpochSec = 0,
  });

  final String trackId;
  final StreamQuality requestedQuality;
  final List<ResolvedAudioStream> formats;
  final ResolvedAudioStream? activeFormat;
  final bool losslessChecked;
  final bool hq320Checked;
  final bool matchedRequested;
  final String fallbackReason;
  final int checkedAtEpochSec;

  bool get hasLossless => formats.any((f) => f.isLossless);
  bool get hasHiRes => formats.any((f) => f.isHiRes);
  bool get hasSpatial => formats.any((f) => f.isSpatial);
  bool get hasHq320 =>
      formats.any((f) => f.resolvedProviderId == 'jiosaavn' && f.bitrateKbps >= 256);

  List<ResolvedAudioStream> get spatialFormats =>
      formats.where((f) => f.isSpatial).toList(growable: false);

  List<ResolvedAudioStream> get losslessFormats =>
      formats.where((f) => f.isLossless).toList(growable: false);

  List<ResolvedAudioStream> get hq320Formats => formats
      .where((f) => !f.isLossless && f.isNonYoutubeProvider)
      .toList(growable: false);

  List<ResolvedAudioStream> get youtubeFormats => formats
      .where((f) => !f.isLossless && !f.isNonYoutubeProvider)
      .toList(growable: false);

  bool get isFresh {
    if (checkedAtEpochSec <= 0) return false;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final ttlSec = (losslessChecked && !hasLossless) ? 90 : 900;
    return (nowSec - checkedAtEpochSec) < ttlSec &&
        formats.every((f) => !f.isExpired);
  }

  TrackQualityBundle copyWith({
    StreamQuality? requestedQuality,
    List<ResolvedAudioStream>? formats,
    ResolvedAudioStream? activeFormat,
    bool? losslessChecked,
    bool? hq320Checked,
    bool? matchedRequested,
    String? fallbackReason,
    int? checkedAtEpochSec,
  }) {
    return TrackQualityBundle(
      trackId: trackId,
      requestedQuality: requestedQuality ?? this.requestedQuality,
      formats: formats ?? this.formats,
      activeFormat: activeFormat ?? this.activeFormat,
      losslessChecked: losslessChecked ?? this.losslessChecked,
      hq320Checked: hq320Checked ?? this.hq320Checked,
      matchedRequested: matchedRequested ?? this.matchedRequested,
      fallbackReason: fallbackReason ?? this.fallbackReason,
      checkedAtEpochSec: checkedAtEpochSec ?? this.checkedAtEpochSec,
    );
  }
}
