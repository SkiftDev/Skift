import 'dart:typed_data';

import 'flac_authenticity_models.dart';
import 'flac_bitstream_decoder.dart';
import 'flac_spectral_analyzer.dart';

/// File stat fingerprint stub for Web targets where direct local filesystem
/// reads are unavailable.
class FlacFileFingerprint {
  const FlacFileFingerprint({
    required this.exists,
    required this.sizeBytes,
    required this.modifiedEpochMs,
  });

  final bool exists;
  final int sizeBytes;
  final int modifiedEpochMs;
}

Future<FlacFileFingerprint> statFlacFile(String filePath) async {
  return const FlacFileFingerprint(
    exists: false,
    sizeBytes: 0,
    modifiedEpochMs: 0,
  );
}

Future<FlacAuthenticityResult> runFlacFileAnalysisInIsolate({
  required String filePath,
  required FlacIntegrityMode mode,
}) async {
  return FlacAuthenticityResult(
    status: FlacAuthenticityStatus.inconclusive,
    flags: const <String>['unsupported_web_filesystem'],
    estimatedCutoffHz: null,
    confidence: 0.0,
    sampleRate: 0,
    containerBitDepth: 0,
    effectiveBitDepth: null,
    channels: 0,
    md5Status: FlacMd5Status.skipped,
    integrityMode: mode,
    analyzedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
    errorDetail: 'Local FLAC filesystem analysis is unavailable on Web.',
  );
}

Future<FlacAuthenticityResult> runFlacBytesAnalysisInIsolate({
  required Uint8List bytes,
  required FlacIntegrityMode mode,
}) async {
  final source = MemoryFlacByteSource(bytes);
  final decodeReport = FlacBitstreamDecoder.decode(source, mode: mode);
  return FlacSpectralAnalyzer.classifyDecodeReport(decodeReport, mode: mode);
}
