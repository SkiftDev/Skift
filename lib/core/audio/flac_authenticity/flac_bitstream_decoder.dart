import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'flac_authenticity_models.dart';

/// Exception raised when a FLAC container or frame violates RFC 9639 structure,
/// CRC-8/CRC-16 checksums, or bounds.
class FlacFormatException implements Exception {
  const FlacFormatException(this.message);

  final String message;

  @override
  String toString() => 'FlacFormatException: $message';
}

/// Abstract random-access byte source so the decoder works seamlessly on both
/// in-memory `Uint8List` buffers (unit tests / web) and `RandomAccessFile`
/// chunks (native Android / iOS / Desktop without loading whole files into RAM).
abstract class FlacByteSource {
  int get length;

  /// Reads up to [count] bytes starting at [offset].
  Uint8List readRange(int offset, int count);
}

/// In-memory [FlacByteSource] backed by a [Uint8List].
class MemoryFlacByteSource implements FlacByteSource {
  const MemoryFlacByteSource(this._bytes);

  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  Uint8List readRange(int offset, int count) {
    if (offset < 0 || offset >= _bytes.length || count <= 0) {
      return Uint8List(0);
    }
    final end = math.min(_bytes.length, offset + count);
    return Uint8List.sublistView(_bytes, offset, end);
  }
}

/// Pure-Dart RFC 9639 FLAC bitstream parser & frame decoder.
///
/// Supports:
/// - `fLaC` container parsing (with optional leading ID3v2 skip)
/// - `STREAMINFO` & `SEEKTABLE` metadata blocks
/// - Full frame decoding: CONSTANT, VERBATIM, FIXED (0..4), LPC (1..32),
///   wasted-bits shift, 4-bit/5-bit Rice & escape partitions,
///   independent + Left/Side + Right/Side + Mid/Side decorrelation
/// - Strict CRC-8 frame header & CRC-16 frame footer verification
/// - Exact integer PCM effective bit-depth inspection (zero-padded 24-bit detection)
/// - Incremental full-stream PCM MD5 verification against `STREAMINFO`
class FlacBitstreamDecoder {
  FlacBitstreamDecoder._();

  static final Uint8List _crc8Table = _buildCrc8Table();
  static final Uint16List _crc16Table = _buildCrc16Table();

  static Uint8List _buildCrc8Table() {
    final table = Uint8List(256);
    for (var i = 0; i < 256; i++) {
      var c = i;
      for (var bit = 0; bit < 8; bit++) {
        c = (c & 0x80) != 0 ? ((c << 1) ^ 0x07) & 0xFF : (c << 1) & 0xFF;
      }
      table[i] = c;
    }
    return table;
  }

  static Uint16List _buildCrc16Table() {
    final table = Uint16List(256);
    for (var i = 0; i < 256; i++) {
      var c = i << 8;
      for (var bit = 0; bit < 8; bit++) {
        c = (c & 0x8000) != 0
            ? ((c << 1) ^ 0x8005) & 0xFFFF
            : (c << 1) & 0xFFFF;
      }
      table[i] = c;
    }
    return table;
  }

  /// Computes FLAC CRC-8 (polynomial `0x07`) over `bytes[start .. end)`.
  static int computeCrc8(Uint8List bytes, int start, int end) {
    var crc = 0;
    for (var i = start; i < end; i++) {
      crc = _crc8Table[crc ^ bytes[i]];
    }
    return crc;
  }

  /// Computes FLAC CRC-16 (polynomial `0x8005`) over `bytes[start .. end)`.
  static int computeCrc16(Uint8List bytes, int start, int end) {
    var crc = 0;
    for (var i = start; i < end; i++) {
      crc = ((crc << 8) ^ _crc16Table[((crc >> 8) ^ bytes[i]) & 0xFF]) & 0xFFFF;
    }
    return crc;
  }

  /// Parses the FLAC header, mandatory `STREAMINFO`, and optional `SEEKTABLE`.
  static FlacStreamInfo parseHeader(FlacByteSource source) {
    if (source.length < 42) {
      throw const FlacFormatException(
        'File too small to contain a valid FLAC header and STREAMINFO block.',
      );
    }

    var offset = 0;
    var hasLeadingId3 = false;

    final magicProbe = source.readRange(0, 10);
    if (magicProbe.length < 4) {
      throw const FlacFormatException('Unable to read FLAC magic bytes.');
    }

    // Some tools prepend an ID3v2 tag before "fLaC". Skip cleanly if valid.
    if (magicProbe.length >= 10 &&
        magicProbe[0] == 0x49 &&
        magicProbe[1] == 0x44 &&
        magicProbe[2] == 0x33) {
      final flags = magicProbe[5];
      final id3Size = ((magicProbe[6] & 0x7F) << 21) |
          ((magicProbe[7] & 0x7F) << 14) |
          ((magicProbe[8] & 0x7F) << 7) |
          (magicProbe[9] & 0x7F);
      final footerBytes = (flags & 0x10) != 0 ? 10 : 0;
      offset = 10 + id3Size + footerBytes;
      hasLeadingId3 = true;
      if (offset + 42 > source.length) {
        throw const FlacFormatException(
          'Truncated file after leading ID3v2 tag.',
        );
      }
    }

    final marker = source.readRange(offset, 4);
    if (marker.length < 4 ||
        marker[0] != 0x66 || // 'f'
        marker[1] != 0x4C || // 'L'
        marker[2] != 0x61 || // 'a'
        marker[3] != 0x43) {
      // 'C'
      throw const FlacFormatException('Missing "fLaC" stream marker.');
    }
    offset += 4;

    FlacStreamInfo? streamInfo;
    final seekPoints = <FlacSeekPoint>[];
    var isLast = false;
    var blockIndex = 0;

    while (!isLast) {
      if (blockIndex >= 128) {
        throw const FlacFormatException(
          'Excessive metadata blocks without last-block flag.',
        );
      }
      if (offset + 4 > source.length) {
        throw const FlacFormatException(
          'Truncated metadata block header.',
        );
      }
      final blkHdr = source.readRange(offset, 4);
      if (blkHdr.length < 4) {
        throw const FlacFormatException('Truncated metadata block header.');
      }
      final headerByte = blkHdr[0];
      isLast = (headerByte & 0x80) != 0;
      final blockType = headerByte & 0x7F;
      final blockLen = (blkHdr[1] << 16) | (blkHdr[2] << 8) | blkHdr[3];
      offset += 4;

      if (blockType == 127) {
        throw const FlacFormatException('Invalid metadata block type 127.');
      }
      if (offset + blockLen > source.length) {
        throw FlacFormatException(
          'Metadata block (type $blockType) extends past end of file.',
        );
      }

      if (blockIndex == 0 && blockType != 0) {
        throw const FlacFormatException(
          'First FLAC metadata block must be STREAMINFO (type 0).',
        );
      }

      if (blockType == 0) {
        if (blockLen != 34) {
          throw FlacFormatException(
            'Invalid STREAMINFO block length: $blockLen (expected 34).',
          );
        }
        final data = source.readRange(offset, 34);
        final minBlockSize = (data[0] << 8) | data[1];
        final maxBlockSize = (data[2] << 8) | data[3];
        final minFrameSize = (data[4] << 16) | (data[5] << 8) | data[6];
        final maxFrameSize = (data[7] << 16) | (data[8] << 8) | data[9];
        final b10 = data[10];
        final b11 = data[11];
        final b12 = data[12];
        final b13 = data[13];
        final sampleRate = (b10 << 12) | (b11 << 4) | ((b12 >> 4) & 0x0F);
        final channels = ((b12 >> 1) & 0x07) + 1;
        final bitDepth = (((b12 & 0x01) << 4) | ((b13 >> 4) & 0x0F)) + 1;
        final totalSamplesHi = b13 & 0x0F;
        final totalSamplesLo =
            (data[14] << 24) | (data[15] << 16) | (data[16] << 8) | data[17];
        final totalSamples = (totalSamplesHi * 0x100000000) + totalSamplesLo;

        if (minBlockSize < 16 || maxBlockSize < minBlockSize) {
          throw FlacFormatException(
            'Invalid STREAMINFO block size bounds ($minBlockSize..$maxBlockSize).',
          );
        }
        if (sampleRate == 0 || sampleRate > 655350) {
          throw FlacFormatException('Invalid STREAMINFO sample rate: $sampleRate.');
        }
        if (bitDepth < 4 || bitDepth > 32) {
          throw FlacFormatException('Invalid STREAMINFO bit depth: $bitDepth.');
        }

        final md5Buf = StringBuffer();
        var allZero = true;
        for (var i = 18; i < 34; i++) {
          final byteVal = data[i];
          if (byteVal != 0) allZero = false;
          md5Buf.write(byteVal.toRadixString(16).padLeft(2, '0'));
        }

        streamInfo = FlacStreamInfo(
          minBlockSize: minBlockSize,
          maxBlockSize: maxBlockSize,
          minFrameSize: minFrameSize,
          maxFrameSize: maxFrameSize,
          sampleRate: sampleRate,
          channels: channels,
          bitDepth: bitDepth,
          totalSamples: totalSamples,
          md5Hex: md5Buf.toString(),
          isMd5Unset: allZero,
          firstFrameOffset: 0, // updated once metadata ends
          hasLeadingId3v2: hasLeadingId3,
        );
      } else if (blockType == 3 && blockLen >= 18 && blockLen % 18 == 0) {
        // Cap seektable read at 64 KB (~3600 seekpoints) for memory safety.
        final bytesToRead = math.min(blockLen, 65536 - (65536 % 18));
        final data = source.readRange(offset, bytesToRead);
        final count = data.length ~/ 18;
        for (var i = 0; i < count; i++) {
          final base = i * 18;
          // Placeholder seekpoint has sampleNumber == 0xFFFFFFFFFFFFFFFF
          if (data[base] == 0xFF &&
              data[base + 1] == 0xFF &&
              data[base + 2] == 0xFF &&
              data[base + 3] == 0xFF &&
              data[base + 4] == 0xFF &&
              data[base + 5] == 0xFF &&
              data[base + 6] == 0xFF &&
              data[base + 7] == 0xFF) {
            continue;
          }
          final sampleNum = _readUint64BE(data, base);
          final streamOff = _readUint64BE(data, base + 8);
          final frameSamples = (data[base + 16] << 8) | data[base + 17];
          if (sampleNum >= 0 && streamOff >= 0 && frameSamples > 0) {
            seekPoints.add(
              FlacSeekPoint(
                sampleNumber: sampleNum,
                streamOffset: streamOff,
                frameSamples: frameSamples,
              ),
            );
          }
        }
      }

      offset += blockLen;
      blockIndex++;
    }

    if (streamInfo == null) {
      throw const FlacFormatException('STREAMINFO metadata block missing.');
    }
    if (offset >= source.length) {
      throw const FlacFormatException('FLAC file contains no audio frames.');
    }

    return FlacStreamInfo(
      minBlockSize: streamInfo.minBlockSize,
      maxBlockSize: streamInfo.maxBlockSize,
      minFrameSize: streamInfo.minFrameSize,
      maxFrameSize: streamInfo.maxFrameSize,
      sampleRate: streamInfo.sampleRate,
      channels: streamInfo.channels,
      bitDepth: streamInfo.bitDepth,
      totalSamples: streamInfo.totalSamples,
      md5Hex: streamInfo.md5Hex,
      isMd5Unset: streamInfo.isMd5Unset,
      firstFrameOffset: offset,
      seekTable: List<FlacSeekPoint>.unmodifiable(seekPoints),
      hasLeadingId3v2: streamInfo.hasLeadingId3v2,
    );
  }

  /// Decodes a FLAC source in either [FlacIntegrityMode.fast] (multi-segment
  /// random-access decode) or [FlacIntegrityMode.full] (full sequential decode
  /// with incremental PCM MD5 verification).
  static FlacDecodeReport decode(
    FlacByteSource source, {
    FlacIntegrityMode mode = FlacIntegrityMode.fast,
  }) {
    FlacStreamInfo info;
    try {
      info = parseHeader(source);
    } on FlacFormatException catch (e) {
      return FlacDecodeReport(
        streamInfo: null,
        segments: const <DecodedPcmSegment>[],
        effectiveBitDepth: null,
        md5Status: FlacMd5Status.skipped,
        framesDecoded: 0,
        totalSamplesDecoded: 0,
        crcErrors: 0,
        flags: const <String>['invalid_header'],
        errorDetail: e.message,
      );
    }

    final flags = <String>[];
    if (info.hasLeadingId3v2) {
      flags.add('leading_id3v2_tag');
    }
    if (info.isMd5Unset) {
      flags.add('md5_unset');
    }

    if (mode == FlacIntegrityMode.full) {
      return _decodeFullStream(source, info, flags);
    }

    // For short tracks (< 30s) or compact files (< 4 MB), sequential decode is
    // fast enough to cover the whole track without needing blind byte seeking.
    final audioBytes = source.length - info.firstFrameOffset;
    if ((info.durationSeconds > 0 && info.durationSeconds <= 30.0) ||
        audioBytes <= 4 * 1024 * 1024) {
      return _decodeFastSequential(source, info, flags);
    }

    return _decodeFastSampledSegments(source, info, flags);
  }

  /// Fast mode for short tracks (<= 30s or <= 4 MB): decodes up to 5 segments
  /// cleanly across the stream while checking CRC-8 and CRC-16.
  static FlacDecodeReport _decodeFastSequential(
    FlacByteSource source,
    FlacStreamInfo info,
    List<String> flags,
  ) {
    final data = source.readRange(
      info.firstFrameOffset,
      source.length - info.firstFrameOffset,
    );
    final segments = <DecodedPcmSegment>[];
    final scale = 1.0 / (1 << (info.bitDepth - 1));
    final targetSegSamples = math.max(
      info.sampleRate * 4,
      info.sampleRate > 48000 ? 16384 : 8192,
    );

    var cursor = 0;
    var framesDecoded = 0;
    var totalSamplesDecoded = 0;
    var crcErrors = 0;
    var sampleBitMask = 0;
    var nonZeroSamples = 0;

    var segBuffers = List<List<double>>.generate(
      info.channels,
      (_) => <double>[],
    );
    var segCount = 0;

    void flushSegment() {
      if (segCount == 0) return;
      segments.add(
        DecodedPcmSegment(
          channels: segBuffers
              .map((ch) => Float64List.fromList(ch))
              .toList(growable: false),
          sampleRate: info.sampleRate,
          sampleCount: segCount,
        ),
      );
      segBuffers = List<List<double>>.generate(
        info.channels,
        (_) => <double>[],
      );
      segCount = 0;
    }

    while (cursor + 6 < data.length && segments.length < 6) {
      final nextIsSync = data[cursor] == 0xFF && (data[cursor + 1] & 0xFE) == 0xF8;
      if (!nextIsSync && framesDecoded > 0) {
        final trailing = _classifyTrailingBytes(
          data,
          cursor,
          data.length - cursor,
          allExpectedSamplesDecoded:
              info.totalSamples > 0 && totalSamplesDecoded == info.totalSamples,
        );
        if (trailing != null) {
          flags.add(trailing);
          break;
        }
      }
      try {
        final frame = _decodeFrame(data, cursor, info);
        cursor = frame.nextOffset;
        framesDecoded++;
        totalSamplesDecoded += frame.blockSize;

        final chCount = math.min(info.channels, frame.channels.length);
        for (var ch = 0; ch < chCount; ch++) {
          final raw = frame.channels[ch];
          final out = segBuffers[ch];
          for (var i = 0; i < frame.blockSize; i++) {
            final v = raw[i];
            if (v != 0) {
              sampleBitMask |= v;
              nonZeroSamples++;
            }
            out.add(v * scale);
          }
        }
        segCount += frame.blockSize;
        if (segCount >= targetSegSamples) {
          flushSegment();
        }
      } on FlacFormatException catch (e) {
        crcErrors++;
        flags.add('frame_decode_error');
        return FlacDecodeReport(
          streamInfo: info,
          segments: segments,
          effectiveBitDepth: _computeEffectiveBitDepth(
            info.bitDepth,
            sampleBitMask,
            nonZeroSamples,
          ),
          md5Status:
              info.isMd5Unset ? FlacMd5Status.unset : FlacMd5Status.skipped,
          framesDecoded: framesDecoded,
          totalSamplesDecoded: totalSamplesDecoded,
          crcErrors: crcErrors,
          flags: flags,
          errorDetail: e.message,
        );
      }
    }
    flushSegment();

    if (framesDecoded == 0) {
      flags.add('no_valid_frames');
      return FlacDecodeReport(
        streamInfo: info,
        segments: const <DecodedPcmSegment>[],
        effectiveBitDepth: null,
        md5Status:
            info.isMd5Unset ? FlacMd5Status.unset : FlacMd5Status.skipped,
        framesDecoded: 0,
        totalSamplesDecoded: 0,
        crcErrors: 1,
        flags: flags,
        errorDetail: 'No valid FLAC frames could be decoded.',
      );
    }

    return FlacDecodeReport(
      streamInfo: info,
      segments: segments,
      effectiveBitDepth: _computeEffectiveBitDepth(
        info.bitDepth,
        sampleBitMask,
        nonZeroSamples,
      ),
      md5Status: info.isMd5Unset ? FlacMd5Status.unset : FlacMd5Status.skipped,
      framesDecoded: framesDecoded,
      totalSamplesDecoded: totalSamplesDecoded,
      crcErrors: crcErrors,
      flags: flags,
    );
  }

  /// Fast mode for full-length tracks: samples 4 non-overlapping 4–5 second
  /// windows across 20%–80% of the track using `SEEKTABLE` or proportional
  /// byte-offset + CRC-validated frame sync.
  static FlacDecodeReport _decodeFastSampledSegments(
    FlacByteSource source,
    FlacStreamInfo info,
    List<String> flags,
  ) {
    final audioStart = info.firstFrameOffset;
    final audioLength = source.length - audioStart;
    final scale = 1.0 / (1 << (info.bitDepth - 1));

    // Target 4.5s per segment across 20%, 40%, 60%, 78% of track.
    const fractions = <double>[0.20, 0.40, 0.60, 0.78];
    final targetSamplesPerSeg = math.min(
      info.sampleRate * 5,
      math.max(info.sampleRate * 4, 16384),
    );
    // Estimate bytes needed per 5s window (with generous headroom for Hi-Res).
    final approxBytesPerSec = info.durationSeconds > 1.0
        ? (audioLength / info.durationSeconds).ceil()
        : (info.sampleRate * info.channels * ((info.bitDepth + 7) ~/ 8));
    final windowBytes = math.min(
      audioLength,
      math.max(256 * 1024, (approxBytesPerSec * 6.5).ceil()),
    );

    final segments = <DecodedPcmSegment>[];
    var framesDecoded = 0;
    var totalSamplesDecoded = 0;
    var crcErrors = 0;
    var sampleBitMask = 0;
    var nonZeroSamples = 0;

    // First verify the very first audio frame at `firstFrameOffset` so a
    // corrupted stream start is caught immediately.
    final headChunk = source.readRange(
      audioStart,
      math.min(audioLength, math.max(65536, info.maxFrameSize * 2)),
    );
    try {
      final firstFrame = _decodeFrame(headChunk, 0, info);
      framesDecoded++;
      totalSamplesDecoded += firstFrame.blockSize;
      for (final ch in firstFrame.channels) {
        for (var i = 0; i < firstFrame.blockSize; i++) {
          final v = ch[i];
          if (v != 0) {
            sampleBitMask |= v;
            nonZeroSamples++;
          }
        }
      }
    } on FlacFormatException catch (e) {
      flags.add('corrupt_initial_frame');
      return FlacDecodeReport(
        streamInfo: info,
        segments: const <DecodedPcmSegment>[],
        effectiveBitDepth: null,
        md5Status:
            info.isMd5Unset ? FlacMd5Status.unset : FlacMd5Status.skipped,
        framesDecoded: 0,
        totalSamplesDecoded: 0,
        crcErrors: 1,
        flags: flags,
        errorDetail: e.message,
      );
    }

    for (final frac in fractions) {
      final targetOffset = _resolveTargetOffset(
        info: info,
        audioStart: audioStart,
        audioLength: audioLength,
        fraction: frac,
      );
      final chunk = source.readRange(targetOffset, windowBytes);
      if (chunk.length < 16) continue;

      final syncPos = _findValidatedFrameStart(chunk, info);
      if (syncPos < 0) continue;

      var cursor = syncPos;
      final segBuffers = List<List<double>>.generate(
        info.channels,
        (_) => <double>[],
      );
      var segSamples = 0;

      while (cursor + 6 < chunk.length && segSamples < targetSamplesPerSeg) {
        try {
          final frame = _decodeFrame(chunk, cursor, info);
          cursor = frame.nextOffset;
          framesDecoded++;
          totalSamplesDecoded += frame.blockSize;

          final chCount = math.min(info.channels, frame.channels.length);
          for (var ch = 0; ch < chCount; ch++) {
            final raw = frame.channels[ch];
            final out = segBuffers[ch];
            for (var i = 0; i < frame.blockSize; i++) {
              final v = raw[i];
              if (v != 0) {
                sampleBitMask |= v;
                nonZeroSamples++;
              }
              out.add(v * scale);
            }
          }
          segSamples += frame.blockSize;
        } on FlacFormatException {
          // Near end of partial window chunk, stop cleanly; only count CRC error
          // if we failed well before the window's tail.
          if (cursor + math.max(info.maxFrameSize, 65536) < chunk.length) {
            crcErrors++;
            flags.add('sampled_frame_crc_error');
          }
          break;
        }
      }

      if (segSamples > 0) {
        segments.add(
          DecodedPcmSegment(
            channels: segBuffers
                .map((ch) => Float64List.fromList(ch))
                .toList(growable: false),
            sampleRate: info.sampleRate,
            sampleCount: segSamples,
          ),
        );
      }
    }

    return FlacDecodeReport(
      streamInfo: info,
      segments: segments,
      effectiveBitDepth: _computeEffectiveBitDepth(
        info.bitDepth,
        sampleBitMask,
        nonZeroSamples,
      ),
      md5Status: info.isMd5Unset ? FlacMd5Status.unset : FlacMd5Status.skipped,
      framesDecoded: framesDecoded,
      totalSamplesDecoded: totalSamplesDecoded,
      crcErrors: crcErrors,
      flags: flags,
      errorDetail: crcErrors > 0
          ? 'CRC/frame integrity failure detected inside sampled audio frames.'
          : null,
    );
  }

  /// Full integrity mode: decodes every frame sequentially from `firstFrameOffset`
  /// to EOF, verifies every CRC-8 and CRC-16, hashes interleaved little-endian
  /// PCM into MD5 incrementally, and harvests 4 active segments for spectral DSP.
  static FlacDecodeReport _decodeFullStream(
    FlacByteSource source,
    FlacStreamInfo info,
    List<String> flags,
  ) {
    final md5DigestSink = _SingleDigestSink();
    final md5ByteSink = md5.startChunkedConversion(md5DigestSink);

    final bytesPerSample = (info.bitDepth + 7) ~/ 8;
    final scale = 1.0 / (1 << (info.bitDepth - 1));

    // Plan up to 4 spectral harvest windows across 20%..80% (or full for short tracks).
    final totalEst = info.totalSamples;
    final targetSegSamples = math.max(info.sampleRate * 4, 8192);
    final harvestStarts = totalEst > info.sampleRate * 25
        ? <int>[
            (totalEst * 0.20).round(),
            (totalEst * 0.40).round(),
            (totalEst * 0.60).round(),
            (totalEst * 0.78).round(),
          ]
        : <int>[0];
    var harvestIdx = 0;
    var activeSegBuffers = List<List<double>>.generate(
      info.channels,
      (_) => <double>[],
    );
    var activeSegCount = 0;
    final segments = <DecodedPcmSegment>[];

    void finishActiveSegment() {
      if (activeSegCount == 0) return;
      segments.add(
        DecodedPcmSegment(
          channels: activeSegBuffers
              .map((ch) => Float64List.fromList(ch))
              .toList(growable: false),
          sampleRate: info.sampleRate,
          sampleCount: activeSegCount,
        ),
      );
      activeSegBuffers = List<List<double>>.generate(
        info.channels,
        (_) => <double>[],
      );
      activeSegCount = 0;
      harvestIdx++;
    }

    const int chunkReadSize = 1024 * 1024; // 1 MB streaming buffer
    var fileOffset = info.firstFrameOffset;
    var bufferStartFileOffset = info.firstFrameOffset;
    var buffer = Uint8List(0);
    var cursor = 0;
    var framesDecoded = 0;
    var totalSamplesDecoded = 0;
    var sampleBitMask = 0;
    var nonZeroSamples = 0;

    // Reusable PCM byte scratch for MD5 streaming.
    var pcmScratch = Uint8List(0);

    bool refillBuffer() {
      final remaining = buffer.length - cursor;
      final availableInFile = source.length - fileOffset;
      if (availableInFile <= 0) return false;

      final toRead = math.min(availableInFile, chunkReadSize);
      final incoming = source.readRange(fileOffset, toRead);
      if (incoming.isEmpty) return false;
      bufferStartFileOffset += cursor;
      fileOffset += incoming.length;

      final nextBuf = Uint8List(remaining + incoming.length);
      if (remaining > 0) {
        nextBuf.setRange(0, remaining, buffer, cursor);
      }
      nextBuf.setRange(remaining, nextBuf.length, incoming);
      buffer = nextBuf;
      cursor = 0;
      return true;
    }

    refillBuffer();

    final minRefillThreshold = math.max(info.maxFrameSize * 2, 262144);

    while (cursor < buffer.length || fileOffset < source.length) {
      if (buffer.length - cursor < minRefillThreshold &&
          fileOffset < source.length) {
        refillBuffer();
      }
      if (cursor >= buffer.length) break;

      final remainingInFile =
          (buffer.length - cursor) + (source.length - fileOffset);
      final nextIsSync = cursor + 2 <= buffer.length &&
          buffer[cursor] == 0xFF &&
          (buffer[cursor + 1] & 0xFE) == 0xF8;
      if (!nextIsSync && framesDecoded > 0) {
        final trailing = _classifyTrailingBytes(
          buffer,
          cursor,
          remainingInFile,
          allExpectedSamplesDecoded:
              info.totalSamples > 0 && totalSamplesDecoded == info.totalSamples,
        );
        if (trailing != null) {
          flags.add(trailing);
          break;
        }
      }

      try {
        _DecodedFrame frame;
        try {
          frame = _decodeFrame(buffer, cursor, info);
        } on FlacFormatException catch (e) {
          // If an oversized frame spans beyond the current window, refill once and retry.
          if (e.message.startsWith('Truncated') ||
              e.message.startsWith('Unexpected EOF')) {
            if (fileOffset < source.length && refillBuffer()) {
              frame = _decodeFrame(buffer, cursor, info);
            } else {
              rethrow;
            }
          } else {
            rethrow;
          }
        }
        cursor = frame.nextOffset;
        framesDecoded++;

        final blockSize = frame.blockSize;
        final chCount = frame.channels.length;
        final neededBytes = blockSize * chCount * bytesPerSample;
        if (pcmScratch.length < neededBytes) {
          pcmScratch = Uint8List(neededBytes);
        }

        // Pack interleaved little-endian signed PCM bytes for RFC 9639 MD5
        // and update effective bit-depth mask.
        var outByte = 0;
        for (var i = 0; i < blockSize; i++) {
          for (var ch = 0; ch < chCount; ch++) {
            final v = frame.channels[ch][i];
            if (v != 0) {
              sampleBitMask |= v;
              nonZeroSamples++;
            }
            if (bytesPerSample == 2) {
              pcmScratch[outByte++] = v & 0xFF;
              pcmScratch[outByte++] = (v >> 8) & 0xFF;
            } else if (bytesPerSample == 3) {
              pcmScratch[outByte++] = v & 0xFF;
              pcmScratch[outByte++] = (v >> 8) & 0xFF;
              pcmScratch[outByte++] = (v >> 16) & 0xFF;
            } else if (bytesPerSample == 1) {
              pcmScratch[outByte++] = v & 0xFF;
            } else {
              pcmScratch[outByte++] = v & 0xFF;
              pcmScratch[outByte++] = (v >> 8) & 0xFF;
              pcmScratch[outByte++] = (v >> 16) & 0xFF;
              pcmScratch[outByte++] = (v >> 24) & 0xFF;
            }
          }
        }
        md5ByteSink.add(Uint8List.sublistView(pcmScratch, 0, outByte));

        // Harvest spectral windows on the fly.
        if (harvestIdx < harvestStarts.length &&
            totalSamplesDecoded + blockSize >= harvestStarts[harvestIdx]) {
          final copyChannels = math.min(info.channels, chCount);
          for (var ch = 0; ch < copyChannels; ch++) {
            final raw = frame.channels[ch];
            final dst = activeSegBuffers[ch];
            for (var i = 0; i < blockSize; i++) {
              dst.add(raw[i] * scale);
            }
          }
          activeSegCount += blockSize;
          if (activeSegCount >= targetSegSamples) {
            finishActiveSegment();
          }
        }

        totalSamplesDecoded += blockSize;
      } on FlacFormatException catch (e) {
        md5ByteSink.close();
        flags.add('frame_integrity_error');
        final trueFileOffset = bufferStartFileOffset + cursor;
        final progressNote = info.totalSamples > 0
            ? ' (file byte $trueFileOffset · $totalSamplesDecoded/${info.totalSamples} samples)'
            : ' (file byte $trueFileOffset)';
        return FlacDecodeReport(
          streamInfo: info,
          segments: segments,
          effectiveBitDepth: _computeEffectiveBitDepth(
            info.bitDepth,
            sampleBitMask,
            nonZeroSamples,
          ),
          md5Status:
              info.isMd5Unset ? FlacMd5Status.unset : FlacMd5Status.mismatch,
          framesDecoded: framesDecoded,
          totalSamplesDecoded: totalSamplesDecoded,
          crcErrors: 1,
          flags: flags,
          errorDetail: '${e.message}$progressNote',
        );
      }
    }

    finishActiveSegment();
    md5ByteSink.close();

    if (framesDecoded == 0) {
      flags.add('no_valid_frames');
      return FlacDecodeReport(
        streamInfo: info,
        segments: const <DecodedPcmSegment>[],
        effectiveBitDepth: null,
        md5Status:
            info.isMd5Unset ? FlacMd5Status.unset : FlacMd5Status.mismatch,
        framesDecoded: 0,
        totalSamplesDecoded: 0,
        crcErrors: 1,
        flags: flags,
        errorDetail: 'No audio frames decoded in full stream.',
      );
    }

    if (info.totalSamples > 0 && totalSamplesDecoded != info.totalSamples) {
      flags.add('sample_count_mismatch');
      return FlacDecodeReport(
        streamInfo: info,
        segments: segments,
        effectiveBitDepth: _computeEffectiveBitDepth(
          info.bitDepth,
          sampleBitMask,
          nonZeroSamples,
        ),
        md5Status:
            info.isMd5Unset ? FlacMd5Status.unset : FlacMd5Status.mismatch,
        framesDecoded: framesDecoded,
        totalSamplesDecoded: totalSamplesDecoded,
        crcErrors: 1,
        flags: flags,
        errorDetail:
            'Decoded $totalSamplesDecoded samples, but STREAMINFO declares ${info.totalSamples}.',
      );
    }

    FlacMd5Status md5Status;
    String? errorDetail;
    if (info.isMd5Unset) {
      md5Status = FlacMd5Status.unset;
    } else {
      final computedHex = md5DigestSink.value?.toString() ?? '';
      if (computedHex == info.md5Hex) {
        md5Status = FlacMd5Status.verified;
      } else {
        md5Status = FlacMd5Status.mismatch;
        flags.add('md5_mismatch');
        errorDetail =
            'PCM MD5 mismatch (expected ${info.md5Hex}, got $computedHex).';
      }
    }

    return FlacDecodeReport(
      streamInfo: info,
      segments: segments,
      effectiveBitDepth: _computeEffectiveBitDepth(
        info.bitDepth,
        sampleBitMask,
        nonZeroSamples,
      ),
      md5Status: md5Status,
      framesDecoded: framesDecoded,
      totalSamplesDecoded: totalSamplesDecoded,
      crcErrors: md5Status == FlacMd5Status.mismatch ? 1 : 0,
      flags: flags,
      errorDetail: errorDetail,
    );
  }

  static int _resolveTargetOffset({
    required FlacStreamInfo info,
    required int audioStart,
    required int audioLength,
    required double fraction,
  }) {
    if (info.seekTable.isNotEmpty && info.totalSamples > 0) {
      final targetSample = (info.totalSamples * fraction).round();
      FlacSeekPoint? best;
      for (final sp in info.seekTable) {
        if (sp.sampleNumber <= targetSample) {
          best = sp;
        } else {
          break;
        }
      }
      if (best != null && best.streamOffset < audioLength) {
        return audioStart + best.streamOffset;
      }
    }
    return audioStart + (audioLength * fraction).round();
  }

  /// Scans forward inside [chunk] for a valid FLAC frame sync code whose
  /// header CRC-8 AND full-frame CRC-16 both validate cleanly.
  static int _findValidatedFrameStart(Uint8List chunk, FlacStreamInfo info) {
    final limit = chunk.length - 6;
    for (var i = 0; i < limit; i++) {
      if (chunk[i] != 0xFF) continue;
      final b1 = chunk[i + 1];
      if ((b1 & 0xFC) != 0xF8) continue;
      try {
        // Attempt full decode + CRC-8 + CRC-16 check to guarantee true sync.
        _decodeFrame(chunk, i, info);
        return i;
      } on FlacFormatException {
        continue;
      }
    }
    return -1;
  }

  /// Determines the effective bit depth from the bitwise OR of all active raw
  /// signed PCM samples. If the lowest `k` bits are always 0, effective bit
  /// depth is `containerBitDepth - k`.
  static int? _computeEffectiveBitDepth(
    int containerBitDepth,
    int sampleBitMask,
    int nonZeroSamples,
  ) {
    if (nonZeroSamples == 0 || sampleBitMask == 0) return null;
    var trailingZeros = 0;
    var mask = sampleBitMask;
    while (trailingZeros < containerBitDepth && (mask & 1) == 0) {
      trailingZeros++;
      mask >>= 1;
    }
    return math.max(1, containerBitDepth - trailingZeros);
  }

  /// Decodes a single FLAC frame starting at [startOffset] in [data],
  /// verifying header CRC-8 and frame footer CRC-16.
  static _DecodedFrame _decodeFrame(
    Uint8List data,
    int startOffset,
    FlacStreamInfo streamInfo,
  ) {
    if (startOffset + 6 > data.length) {
      throw const FlacFormatException('Truncated frame header.');
    }

    final b0 = data[startOffset];
    final b1 = data[startOffset + 1];
    // Sync code: 14 bits 0b11111111111110 + 1 reserved bit 0 + 1 blocking strategy
    if (b0 != 0xFF || (b1 & 0xFE) != 0xF8) {
      throw FlacFormatException(
        'Invalid FLAC frame sync code at offset $startOffset.',
      );
    }

    final b2 = data[startOffset + 2];
    final b3 = data[startOffset + 3];
    final blockSizeCode = (b2 >> 4) & 0x0F;
    final sampleRateCode = b2 & 0x0F;
    final channelAssignment = (b3 >> 4) & 0x0F;
    final sampleSizeCode = (b3 >> 1) & 0x07;
    final reservedBit = b3 & 0x01;
    if (reservedBit != 0) {
      throw const FlacFormatException('Non-zero reserved bit in frame header.');
    }

    // Channel count
    int channels;
    if (channelAssignment <= 7) {
      channels = channelAssignment + 1;
    } else if (channelAssignment <= 10) {
      channels = 2;
    } else {
      throw FlacFormatException(
        'Reserved channel assignment $channelAssignment.',
      );
    }
    if (channels != streamInfo.channels) {
      throw FlacFormatException(
        'Frame channel count ($channels) differs from STREAMINFO (${streamInfo.channels}).',
      );
    }

    // Sample size
    final int bitDepth;
    switch (sampleSizeCode) {
      case 0:
        bitDepth = streamInfo.bitDepth;
      case 1:
        bitDepth = 8;
      case 2:
        bitDepth = 12;
      case 4:
        bitDepth = 16;
      case 5:
        bitDepth = 20;
      case 6:
        bitDepth = 24;
      case 7:
        bitDepth = 32;
      default:
        throw FlacFormatException('Reserved sample size code $sampleSizeCode.');
    }

    var pos = startOffset + 4;

    // UTF-8 coded frame or sample number (1..7 bytes)
    pos = _skipUtf8Number(data, pos);

    // Block size
    int blockSize;
    if (blockSizeCode == 0) {
      throw const FlacFormatException('Reserved block size code 0.');
    } else if (blockSizeCode == 1) {
      blockSize = 192;
    } else if (blockSizeCode >= 2 && blockSizeCode <= 5) {
      blockSize = 576 << (blockSizeCode - 2);
    } else if (blockSizeCode == 6) {
      if (pos >= data.length) {
        throw const FlacFormatException('Truncated 8-bit block size.');
      }
      blockSize = data[pos++] + 1;
    } else if (blockSizeCode == 7) {
      if (pos + 2 > data.length) {
        throw const FlacFormatException('Truncated 16-bit block size.');
      }
      blockSize = ((data[pos] << 8) | data[pos + 1]) + 1;
      pos += 2;
    } else {
      blockSize = 256 << (blockSizeCode - 8);
    }

    if (blockSize <= 0 || blockSize > 65535) {
      throw FlacFormatException('Out-of-range block size: $blockSize.');
    }

    // Sample rate
    int sampleRate;
    switch (sampleRateCode) {
      case 0:
        sampleRate = streamInfo.sampleRate;
      case 1:
        sampleRate = 88200;
      case 2:
        sampleRate = 176400;
      case 3:
        sampleRate = 192000;
      case 4:
        sampleRate = 8000;
      case 5:
        sampleRate = 16000;
      case 6:
        sampleRate = 22050;
      case 7:
        sampleRate = 24000;
      case 8:
        sampleRate = 32000;
      case 9:
        sampleRate = 44100;
      case 10:
        sampleRate = 48000;
      case 11:
        sampleRate = 96000;
      case 12:
        if (pos >= data.length) {
          throw const FlacFormatException('Truncated 8-bit kHz sample rate.');
        }
        sampleRate = data[pos++] * 1000;
      case 13:
        if (pos + 2 > data.length) {
          throw const FlacFormatException('Truncated 16-bit Hz sample rate.');
        }
        sampleRate = (data[pos] << 8) | data[pos + 1];
        pos += 2;
      case 14:
        if (pos + 2 > data.length) {
          throw const FlacFormatException('Truncated 16-bit 10xHz sample rate.');
        }
        sampleRate = ((data[pos] << 8) | data[pos + 1]) * 10;
        pos += 2;
      default:
        throw const FlacFormatException('Invalid sample rate code 15.');
    }
    if (sampleRate != streamInfo.sampleRate) {
      throw FlacFormatException(
        'Frame sample rate ($sampleRate) differs from STREAMINFO (${streamInfo.sampleRate}).',
      );
    }

    // Frame header CRC-8 verification
    if (pos >= data.length) {
      throw const FlacFormatException('Truncated frame header CRC-8.');
    }
    final expectedCrc8 = data[pos];
    final computedCrc8 = computeCrc8(data, startOffset, pos);
    if (expectedCrc8 != computedCrc8) {
      throw const FlacFormatException('Frame header CRC-8 mismatch.');
    }
    pos++;

    // Decode subframes
    final reader = _FlacBitReader(data, pos);
    final channelBuffers = List<Int32List>.generate(
      channels,
      (_) => Int32List(blockSize),
    );

    for (var ch = 0; ch < channels; ch++) {
      var subBps = bitDepth;
      if ((channelAssignment == 8 && ch == 1) ||
          (channelAssignment == 9 && ch == 0) ||
          (channelAssignment == 10 && ch == 1)) {
        subBps += 1;
      }
      _decodeSubframe(reader, channelBuffers[ch], blockSize, subBps);
    }

    // Channel decorrelation (RFC 9639 §4.3)
    if (channelAssignment == 8) {
      // Left/Side -> right = left - side
      final left = channelBuffers[0];
      final side = channelBuffers[1];
      for (var i = 0; i < blockSize; i++) {
        side[i] = left[i] - side[i];
      }
    } else if (channelAssignment == 9) {
      // Right/Side -> left = right + side
      final side = channelBuffers[0];
      final right = channelBuffers[1];
      for (var i = 0; i < blockSize; i++) {
        side[i] = right[i] + side[i];
      }
    } else if (channelAssignment == 10) {
      // Mid/Side
      final mid = channelBuffers[0];
      final side = channelBuffers[1];
      for (var i = 0; i < blockSize; i++) {
        final s = side[i];
        final m = (mid[i] << 1) | (s & 1);
        mid[i] = (m + s) >> 1;
        side[i] = (m - s) >> 1;
      }
    }

    // Zero-pad to byte boundary
    reader.alignToByte();
    final footerOffset = reader.byteOffset;
    if (footerOffset + 2 > data.length) {
      throw const FlacFormatException('Truncated frame footer CRC-16.');
    }

    // Verify CRC-16 over entire frame before footer
    final expectedCrc16 = (data[footerOffset] << 8) | data[footerOffset + 1];
    final computedCrc16 = computeCrc16(data, startOffset, footerOffset);
    if (expectedCrc16 != computedCrc16) {
      throw const FlacFormatException('Frame footer CRC-16 mismatch.');
    }

    return _DecodedFrame(
      channels: channelBuffers,
      blockSize: blockSize,
      nextOffset: footerOffset + 2,
    );
  }

  static int _skipUtf8Number(Uint8List data, int pos) {
    if (pos >= data.length) {
      throw const FlacFormatException('Truncated UTF-8 frame/sample number.');
    }
    final first = data[pos++];
    int extraBytes;
    if ((first & 0x80) == 0) {
      extraBytes = 0;
    } else if ((first & 0xE0) == 0xC0) {
      extraBytes = 1;
    } else if ((first & 0xF0) == 0xE0) {
      extraBytes = 2;
    } else if ((first & 0xF8) == 0xF0) {
      extraBytes = 3;
    } else if ((first & 0xFC) == 0xF8) {
      extraBytes = 4;
    } else if ((first & 0xFE) == 0xFC) {
      extraBytes = 5;
    } else if (first == 0xFE) {
      extraBytes = 6;
    } else {
      throw const FlacFormatException('Invalid UTF-8 coded frame number.');
    }
    if (pos + extraBytes > data.length) {
      throw const FlacFormatException('Truncated UTF-8 coded frame number.');
    }
    for (var i = 0; i < extraBytes; i++) {
      if ((data[pos++] & 0xC0) != 0x80) {
        throw const FlacFormatException('Invalid UTF-8 continuation byte.');
      }
    }
    return pos;
  }

  static void _decodeSubframe(
    _FlacBitReader reader,
    Int32List out,
    int blockSize,
    int subframeBps,
  ) {
    final zeroPad = reader.readBits(1);
    if (zeroPad != 0) {
      throw const FlacFormatException('Invalid subframe header padding bit.');
    }
    final typeCode = reader.readBits(6);
    final hasWasted = reader.readBits(1) == 1;
    var wastedBits = 0;
    if (hasWasted) {
      wastedBits = reader.readUnaryZeros() + 1;
      if (wastedBits >= subframeBps) {
        throw FlacFormatException(
          'Wasted bits ($wastedBits) >= subframe bit depth ($subframeBps).',
        );
      }
    }
    final bps = subframeBps - wastedBits;

    if (typeCode == 0) {
      // CONSTANT
      final val = reader.readSignedBits(bps);
      out.fillRange(0, blockSize, val);
    } else if (typeCode == 1) {
      // VERBATIM
      for (var i = 0; i < blockSize; i++) {
        out[i] = reader.readSignedBits(bps);
      }
    } else if (typeCode >= 8 && typeCode <= 12) {
      // FIXED
      final order = typeCode - 8;
      if (order > blockSize) {
        throw FlacFormatException(
          'FIXED predictor order ($order) exceeds block size ($blockSize).',
        );
      }
      for (var i = 0; i < order; i++) {
        out[i] = reader.readSignedBits(bps);
      }
      _decodeResidual(reader, out, blockSize, order);
      _restoreFixedPrediction(out, blockSize, order);
    } else if (typeCode >= 32 && typeCode <= 63) {
      // LPC
      final order = (typeCode - 32) + 1;
      if (order > blockSize) {
        throw FlacFormatException(
          'LPC predictor order ($order) exceeds block size ($blockSize).',
        );
      }
      for (var i = 0; i < order; i++) {
        out[i] = reader.readSignedBits(bps);
      }
      final precisionCode = reader.readBits(4);
      if (precisionCode == 15) {
        throw const FlacFormatException('Invalid LPC coefficient precision 15.');
      }
      final qlpPrecision = precisionCode + 1;
      final qlpShift = reader.readSignedBits(5);
      if (qlpShift < 0) {
        throw FlacFormatException('Negative LPC shift ($qlpShift).');
      }
      final coefs = Int32List(order);
      for (var i = 0; i < order; i++) {
        coefs[i] = reader.readSignedBits(qlpPrecision);
      }
      _decodeResidual(reader, out, blockSize, order);
      _restoreLpcPrediction(out, blockSize, order, coefs, qlpShift);
    } else {
      throw FlacFormatException('Reserved subframe type code $typeCode.');
    }

    if (wastedBits > 0) {
      for (var i = 0; i < blockSize; i++) {
        out[i] = out[i] << wastedBits;
      }
    }
  }

  static void _decodeResidual(
    _FlacBitReader reader,
    Int32List out,
    int blockSize,
    int predictorOrder,
  ) {
    final codingMethod = reader.readBits(2);
    if (codingMethod > 1) {
      throw FlacFormatException('Reserved residual coding method $codingMethod.');
    }
    final paramBits = codingMethod == 0 ? 4 : 5;
    final escapeCode = codingMethod == 0 ? 15 : 31;

    final partitionOrder = reader.readBits(4);
    final numPartitions = 1 << partitionOrder;
    if (blockSize % numPartitions != 0) {
      throw FlacFormatException(
        'Block size ($blockSize) not divisible by partition count ($numPartitions).',
      );
    }
    final partitionSamples = blockSize >> partitionOrder;
    if (partitionSamples < predictorOrder) {
      throw FlacFormatException(
        'Partition size ($partitionSamples) smaller than predictor order ($predictorOrder).',
      );
    }

    var sampleIdx = predictorOrder;
    for (var p = 0; p < numPartitions; p++) {
      final count =
          p == 0 ? partitionSamples - predictorOrder : partitionSamples;
      final riceParam = reader.readBits(paramBits);
      if (riceParam == escapeCode) {
        final rawBits = reader.readBits(5);
        if (rawBits == 0) {
          for (var i = 0; i < count; i++) {
            out[sampleIdx++] = 0;
          }
        } else {
          for (var i = 0; i < count; i++) {
            out[sampleIdx++] = reader.readSignedBits(rawBits);
          }
        }
      } else {
        for (var i = 0; i < count; i++) {
          final q = reader.readUnaryZeros();
          final r = riceParam > 0 ? reader.readBits(riceParam) : 0;
          final u = (q << riceParam) | r;
          out[sampleIdx++] = (u & 1) == 0 ? (u >> 1) : -((u >> 1) + 1);
        }
      }
    }
  }

  static void _restoreFixedPrediction(
    Int32List out,
    int blockSize,
    int order,
  ) {
    switch (order) {
      case 0:
        return;
      case 1:
        for (var i = 1; i < blockSize; i++) {
          out[i] += out[i - 1];
        }
      case 2:
        for (var i = 2; i < blockSize; i++) {
          out[i] += 2 * out[i - 1] - out[i - 2];
        }
      case 3:
        for (var i = 3; i < blockSize; i++) {
          out[i] += 3 * out[i - 1] - 3 * out[i - 2] + out[i - 3];
        }
      case 4:
        for (var i = 4; i < blockSize; i++) {
          out[i] += 4 * out[i - 1] -
              6 * out[i - 2] +
              4 * out[i - 3] -
              out[i - 4];
        }
    }
  }

  static void _restoreLpcPrediction(
    Int32List out,
    int blockSize,
    int order,
    Int32List coefs,
    int shift,
  ) {
    for (var i = order; i < blockSize; i++) {
      var sum = 0;
      for (var j = 0; j < order; j++) {
        sum += coefs[j] * out[i - 1 - j];
      }
      out[i] += sum >> shift;
    }
  }

  /// Detects harmless trailing metadata or zero-padding after the final FLAC
  /// audio frame (e.g. ID3v1, APEv2, or trailing zeros appended by taggers) so
  /// full-file MD5 verification still runs against the decoded PCM stream.
  static String? _classifyTrailingBytes(
    Uint8List buf,
    int offset,
    int remainingInFile, {
    required bool allExpectedSamplesDecoded,
  }) {
    final avail = buf.length - offset;
    if (avail <= 0) return null;

    // ID3v1 footer: 128 bytes starting with "TAG"
    if (remainingInFile == 128 &&
        avail >= 3 &&
        buf[offset] == 0x54 &&
        buf[offset + 1] == 0x41 &&
        buf[offset + 2] == 0x47) {
      return 'trailing_id3v1_tag';
    }

    // APEv2 tag header/footer starting with "APETAGEX"
    if (avail >= 8 &&
        buf[offset] == 0x41 &&
        buf[offset + 1] == 0x50 &&
        buf[offset + 2] == 0x45 &&
        buf[offset + 3] == 0x54 &&
        buf[offset + 4] == 0x41 &&
        buf[offset + 5] == 0x47 &&
        buf[offset + 6] == 0x45 &&
        buf[offset + 7] == 0x58) {
      return 'trailing_apev2_tag';
    }

    // Trailing zero padding at EOF
    if (remainingInFile == avail && remainingInFile <= 65536) {
      var allZeros = true;
      for (var i = offset; i < buf.length; i++) {
        if (buf[i] != 0) {
          allZeros = false;
          break;
        }
      }
      if (allZeros) return 'trailing_zero_padding';
    }

    // All samples declared in STREAMINFO are already decoded cleanly; any
    // non-sync trailing bytes will be gated by the full PCM MD5 check next.
    if (allExpectedSamplesDecoded) {
      return 'trailing_non_audio_bytes';
    }

    return null;
  }

  static int _readUint64BE(Uint8List data, int offset) {
    var val = 0;
    for (var i = 0; i < 8; i++) {
      val = (val << 8) | data[offset + i];
    }
    return val;
  }
}

class _DecodedFrame {
  const _DecodedFrame({
    required this.channels,
    required this.blockSize,
    required this.nextOffset,
  });

  final List<Int32List> channels;
  final int blockSize;
  final int nextOffset;
}

class _FlacBitReader {
  _FlacBitReader(this._data, this._bytePos);

  final Uint8List _data;
  int _bytePos;
  int _bitPos = 0; // 0..7 (MSB first)

  int get byteOffset => _bytePos;

  int readBits(int count) {
    if (count == 0) return 0;
    if (count < 0 || count > 56) {
      throw FlacFormatException('Invalid bit read count: $count.');
    }
    var result = 0;
    var remaining = count;

    while (remaining > 0) {
      if (_bytePos >= _data.length) {
        throw const FlacFormatException('Unexpected EOF while reading bits.');
      }
      final avail = 8 - _bitPos;
      if (remaining >= avail) {
        final mask = (1 << avail) - 1;
        result = (result << avail) | (_data[_bytePos] & mask);
        remaining -= avail;
        _bytePos++;
        _bitPos = 0;
      } else {
        final shift = avail - remaining;
        final mask = (1 << remaining) - 1;
        result = (result << remaining) | ((_data[_bytePos] >> shift) & mask);
        _bitPos += remaining;
        remaining = 0;
      }
    }
    return result;
  }

  int readSignedBits(int count) {
    if (count <= 0) return 0;
    final raw = readBits(count);
    final signBit = 1 << (count - 1);
    return (raw & signBit) != 0 ? raw - (1 << count) : raw;
  }

  int readUnaryZeros() {
    var zeros = 0;
    while (true) {
      if (_bytePos >= _data.length) {
        throw const FlacFormatException('Unexpected EOF in Rice unary code.');
      }
      final cur = _data[_bytePos];
      final avail = 8 - _bitPos;
      final shifted = (cur << _bitPos) & 0xFF;
      if (shifted == 0) {
        zeros += avail;
        _bytePos++;
        _bitPos = 0;
        if (zeros > 1 << 20) {
          throw const FlacFormatException('Runaway Rice unary zero count.');
        }
      } else {
        // Find leading zeros within the remaining bits of current byte.
        var b = shifted;
        var count = 0;
        while ((b & 0x80) == 0) {
          count++;
          b = (b << 1) & 0xFF;
        }
        zeros += count;
        _bitPos += count + 1; // consume the terminating '1' bit
        if (_bitPos >= 8) {
          _bytePos++;
          _bitPos -= 8;
        }
        return zeros;
      }
    }
  }

  void alignToByte() {
    if (_bitPos != 0) {
      final rem = 8 - _bitPos;
      final pad = readBits(rem);
      if (pad != 0) {
        throw const FlacFormatException('Non-zero frame alignment padding bits.');
      }
    }
  }
}

class _SingleDigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
