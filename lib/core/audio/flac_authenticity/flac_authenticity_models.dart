import 'package:flutter/foundation.dart';

/// Top-level authenticity & integrity verdict for a `.flac` file.
enum FlacAuthenticityStatus {
  authentic('authentic', 'Authentic Lossless'),
  lossyTranscode('lossy_transcode', 'Lossy Transcode'),
  upsampledHires('upsampled_hires', 'Upsampled Hi-Res'),
  fakeBitDepth('fake_bit_depth', 'Fake Bit Depth'),
  corrupted('corrupted', 'Corrupted FLAC'),
  inconclusive('inconclusive', 'Inconclusive');

  const FlacAuthenticityStatus(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static FlacAuthenticityStatus fromWireValue(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw || v.name == raw) return v;
    }
    return FlacAuthenticityStatus.inconclusive;
  }
}

/// Verification status of the embedded `STREAMINFO` 128-bit PCM MD5 signature.
enum FlacMd5Status {
  verified('verified', 'MD5 Verified'),
  mismatch('mismatch', 'MD5 Mismatch'),
  unset('unset', 'MD5 Unset'),
  skipped('skipped', 'Fast Check (MD5 Skipped)');

  const FlacMd5Status(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static FlacMd5Status fromWireValue(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw || v.name == raw) return v;
    }
    return FlacMd5Status.skipped;
  }
}

/// Depth of integrity verification to execute during analysis.
enum FlacIntegrityMode {
  /// Validates `fLaC` container, `STREAMINFO`, and CRC-8/CRC-16 on sampled
  /// active audio segments (fast, low I/O, suitable for batch library scans).
  fast('fast'),

  /// Decodes the full FLAC bitstream sequentially, checking every frame's
  /// CRC-8/CRC-16 and comparing the decoded PCM MD5 against `STREAMINFO`.
  full('full');

  const FlacIntegrityMode(this.wireValue);

  final String wireValue;

  static FlacIntegrityMode fromWireValue(String? raw) {
    return raw == 'full' ? FlacIntegrityMode.full : FlacIntegrityMode.fast;
  }
}

/// A single entry from a FLAC `SEEKTABLE` metadata block.
@immutable
class FlacSeekPoint {
  const FlacSeekPoint({
    required this.sampleNumber,
    required this.streamOffset,
    required this.frameSamples,
  });

  final int sampleNumber;
  final int streamOffset;
  final int frameSamples;
}

/// Parsed fields from the mandatory FLAC `STREAMINFO` metadata block.
@immutable
class FlacStreamInfo {
  const FlacStreamInfo({
    required this.minBlockSize,
    required this.maxBlockSize,
    required this.minFrameSize,
    required this.maxFrameSize,
    required this.sampleRate,
    required this.channels,
    required this.bitDepth,
    required this.totalSamples,
    required this.md5Hex,
    required this.isMd5Unset,
    required this.firstFrameOffset,
    this.seekTable = const <FlacSeekPoint>[],
    this.hasLeadingId3v2 = false,
  });

  final int minBlockSize;
  final int maxBlockSize;
  final int minFrameSize;
  final int maxFrameSize;
  final int sampleRate;
  final int channels;
  final int bitDepth;
  final int totalSamples;
  final String md5Hex;
  final bool isMd5Unset;
  final int firstFrameOffset;
  final List<FlacSeekPoint> seekTable;
  final bool hasLeadingId3v2;

  double get durationSeconds =>
      sampleRate > 0 && totalSamples > 0 ? totalSamples / sampleRate : 0.0;

  double get nyquistHz => sampleRate / 2.0;
}

/// Public result contract returned by the FLAC Authenticity & Integrity Analyzer.
@immutable
class FlacAuthenticityResult {
  const FlacAuthenticityResult({
    required this.status,
    required this.flags,
    required this.estimatedCutoffHz,
    required this.confidence,
    required this.sampleRate,
    required this.containerBitDepth,
    required this.effectiveBitDepth,
    required this.channels,
    required this.md5Status,
    this.bandEnergiesDb = const <double>[],
    this.bandFrequenciesHz = const <double>[],
    this.integrityMode = FlacIntegrityMode.fast,
    this.analyzedAtEpochMs = 0,
    this.errorDetail,
  });

  final FlacAuthenticityStatus status;
  final List<String> flags;
  final double? estimatedCutoffHz;
  final double confidence;
  final int sampleRate;
  final int containerBitDepth;
  final int? effectiveBitDepth;
  final int channels;
  final FlacMd5Status md5Status;
  final List<double> bandEnergiesDb;
  final List<double> bandFrequenciesHz;
  final FlacIntegrityMode integrityMode;
  final int analyzedAtEpochMs;
  final String? errorDetail;

  bool get isAuthentic => status == FlacAuthenticityStatus.authentic;
  bool get isSuspicious =>
      status == FlacAuthenticityStatus.lossyTranscode ||
      status == FlacAuthenticityStatus.upsampledHires ||
      status == FlacAuthenticityStatus.fakeBitDepth ||
      status == FlacAuthenticityStatus.corrupted;

  String get formattedCutoff {
    final hz = estimatedCutoffHz;
    if (hz == null || hz <= 0) return 'N/A';
    return '${(hz / 1000.0).toStringAsFixed(1)} kHz';
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'status': status.wireValue,
      'flags': flags,
      'estimatedCutoffHz': estimatedCutoffHz,
      'confidence': double.parse(confidence.toStringAsFixed(3)),
      'sampleRate': sampleRate,
      'containerBitDepth': containerBitDepth,
      'effectiveBitDepth': effectiveBitDepth,
      'channels': channels,
      'md5Status': md5Status.wireValue,
      'bandEnergiesDb': bandEnergiesDb
          .map((v) => double.parse(v.toStringAsFixed(1)))
          .toList(growable: false),
      'bandFrequenciesHz': bandFrequenciesHz
          .map((v) => double.parse(v.toStringAsFixed(0)))
          .toList(growable: false),
      'integrityMode': integrityMode.wireValue,
      'analyzedAtEpochMs': analyzedAtEpochMs,
      if (errorDetail != null) 'errorDetail': errorDetail,
    };
  }

  factory FlacAuthenticityResult.fromJson(Map<String, dynamic> json) {
    final rawFlags = json['flags'];
    final flags = rawFlags is List
        ? rawFlags.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    final rawBands = json['bandEnergiesDb'];
    final bands = rawBands is List
        ? rawBands
            .whereType<num>()
            .map((e) => e.toDouble())
            .toList(growable: false)
        : const <double>[];

    final rawFreqs = json['bandFrequenciesHz'];
    final freqs = rawFreqs is List
        ? rawFreqs
            .whereType<num>()
            .map((e) => e.toDouble())
            .toList(growable: false)
        : const <double>[];

    final cutoffRaw = json['estimatedCutoffHz'];
    final confRaw = json['confidence'];
    final srRaw = json['sampleRate'];
    final containerBitsRaw = json['containerBitDepth'];
    final effectiveBitsRaw = json['effectiveBitDepth'];
    final chRaw = json['channels'];
    final tsRaw = json['analyzedAtEpochMs'];

    return FlacAuthenticityResult(
      status: FlacAuthenticityStatus.fromWireValue(json['status']?.toString()),
      flags: flags,
      estimatedCutoffHz: cutoffRaw is num ? cutoffRaw.toDouble() : null,
      confidence: confRaw is num ? confRaw.toDouble().clamp(0.0, 1.0) : 0.0,
      sampleRate: srRaw is num ? srRaw.toInt() : 0,
      containerBitDepth:
          containerBitsRaw is num ? containerBitsRaw.toInt() : 0,
      effectiveBitDepth:
          effectiveBitsRaw is num ? effectiveBitsRaw.toInt() : null,
      channels: chRaw is num ? chRaw.toInt() : 0,
      md5Status: FlacMd5Status.fromWireValue(json['md5Status']?.toString()),
      bandEnergiesDb: bands,
      bandFrequenciesHz: freqs,
      integrityMode: FlacIntegrityMode.fromWireValue(
        json['integrityMode']?.toString(),
      ),
      analyzedAtEpochMs: tsRaw is num ? tsRaw.toInt() : 0,
      errorDetail: json['errorDetail']?.toString(),
    );
  }
}

/// Represents a decoded active segment of multi-channel normalized floating-point
/// PCM samples (`[-1.0, 1.0]`) ready for Welch PSD spectral analysis.
class DecodedPcmSegment {
  const DecodedPcmSegment({
    required this.channels,
    required this.sampleRate,
    required this.sampleCount,
  });

  /// Channel-major PCM buffers: `channels[ch][sampleIndex]` in `[-1.0, 1.0]`.
  final List<Float64List> channels;
  final int sampleRate;
  final int sampleCount;
}

/// Output from decoding a FLAC stream (either sampled fast segments or full stream).
class FlacDecodeReport {
  const FlacDecodeReport({
    required this.streamInfo,
    required this.segments,
    required this.effectiveBitDepth,
    required this.md5Status,
    required this.framesDecoded,
    required this.totalSamplesDecoded,
    required this.crcErrors,
    this.flags = const <String>[],
    this.errorDetail,
  });

  final FlacStreamInfo? streamInfo;
  final List<DecodedPcmSegment> segments;
  final int? effectiveBitDepth;
  final FlacMd5Status md5Status;
  final int framesDecoded;
  final int totalSamplesDecoded;
  final int crcErrors;
  final List<String> flags;
  final String? errorDetail;

  bool get isCorrupted => errorDetail != null || crcErrors > 0;
}
