import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'flac_authenticity_models.dart';
import 'flac_bitstream_decoder.dart';
import 'flac_spectral_analyzer.dart';

/// File stat fingerprint used for fast cache keying without hashing the whole file.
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

/// Reads file size & mtime cheaply for cache invalidation.
Future<FlacFileFingerprint> statFlacFile(String filePath) async {
  try {
    final file = File(filePath);
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) {
      return const FlacFileFingerprint(
        exists: false,
        sizeBytes: 0,
        modifiedEpochMs: 0,
      );
    }
    return FlacFileFingerprint(
      exists: true,
      sizeBytes: stat.size,
      modifiedEpochMs: stat.modified.millisecondsSinceEpoch,
    );
  } catch (_) {
    return const FlacFileFingerprint(
      exists: false,
      sizeBytes: 0,
      modifiedEpochMs: 0,
    );
  }
}

/// Runs FLAC decoding + Welch PSD analysis in a background Dart [Isolate] so
/// audio playback and UI rendering never stutter.
Future<FlacAuthenticityResult> runFlacFileAnalysisInIsolate({
  required String filePath,
  required FlacIntegrityMode mode,
}) {
  return Isolate.run<FlacAuthenticityResult>(
    () => _analyzeFlacFileSync(filePath, mode),
  );
}

/// Runs in-memory FLAC buffer analysis inside a background Dart [Isolate].
Future<FlacAuthenticityResult> runFlacBytesAnalysisInIsolate({
  required Uint8List bytes,
  required FlacIntegrityMode mode,
}) {
  return Isolate.run<FlacAuthenticityResult>(
    () => _analyzeFlacBytesSync(bytes, mode),
  );
}

FlacAuthenticityResult _analyzeFlacFileSync(
  String filePath,
  FlacIntegrityMode mode,
) {
  final file = File(filePath);
  if (!file.existsSync()) {
    return FlacAuthenticityResult(
      status: FlacAuthenticityStatus.corrupted,
      flags: const <String>['file_not_found'],
      estimatedCutoffHz: null,
      confidence: 1.0,
      sampleRate: 0,
      containerBitDepth: 0,
      effectiveBitDepth: null,
      channels: 0,
      md5Status: FlacMd5Status.skipped,
      integrityMode: mode,
      analyzedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      errorDetail: 'FLAC file does not exist at path.',
    );
  }

  RandomAccessFile? raf;
  try {
    raf = file.openSync(mode: FileMode.read);
    final source = _RandomAccessFlacSource(raf, raf.lengthSync());
    final decodeReport = FlacBitstreamDecoder.decode(source, mode: mode);
    return FlacSpectralAnalyzer.classifyDecodeReport(decodeReport, mode: mode);
  } catch (e) {
    return FlacAuthenticityResult(
      status: FlacAuthenticityStatus.corrupted,
      flags: const <String>['io_read_error'],
      estimatedCutoffHz: null,
      confidence: 1.0,
      sampleRate: 0,
      containerBitDepth: 0,
      effectiveBitDepth: null,
      channels: 0,
      md5Status: FlacMd5Status.skipped,
      integrityMode: mode,
      analyzedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      errorDetail: 'Unable to read FLAC file: $e',
    );
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

FlacAuthenticityResult _analyzeFlacBytesSync(
  Uint8List bytes,
  FlacIntegrityMode mode,
) {
  final source = MemoryFlacByteSource(bytes);
  final decodeReport = FlacBitstreamDecoder.decode(source, mode: mode);
  return FlacSpectralAnalyzer.classifyDecodeReport(decodeReport, mode: mode);
}

class _RandomAccessFlacSource implements FlacByteSource {
  _RandomAccessFlacSource(this._raf, this.length);

  final RandomAccessFile _raf;

  @override
  final int length;

  @override
  Uint8List readRange(int offset, int count) {
    if (offset < 0 || offset >= length || count <= 0) {
      return Uint8List(0);
    }
    final safeCount = math.min(count, length - offset);
    _raf.setPositionSync(offset);
    return _raf.readSync(safeCount);
  }
}
