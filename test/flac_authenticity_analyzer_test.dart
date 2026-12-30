import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/flac_authenticity/flac_authenticity.dart';

/// Minimal RFC 9639 compliant FLAC encoder (VERBATIM + FIXED-1 frames with
/// real CRC-8, CRC-16, and STREAMINFO PCM MD5) used purely to build deterministic
/// `.flac` test fixtures with zero external files.
Uint8List _encodeTestFlac({
  required List<Int32List> channels,
  required int sampleRate,
  required int bitDepth,
  int blockSize = 4096,
  bool zeroMd5 = false,
  bool corruptMd5 = false,
  bool useMidSide = false,
  bool prependId3 = false,
}) {
  final chCount = channels.length;
  final totalSamples = channels.first.length;
  final bytesPerSample = (bitDepth + 7) ~/ 8;

  // Compute exact RFC 9639 interleaved little-endian PCM MD5
  final pcmBytes = Uint8List(totalSamples * chCount * bytesPerSample);
  var outIdx = 0;
  for (var i = 0; i < totalSamples; i++) {
    for (var ch = 0; ch < chCount; ch++) {
      final v = channels[ch][i];
      for (var b = 0; b < bytesPerSample; b++) {
        pcmBytes[outIdx++] = (v >> (8 * b)) & 0xFF;
      }
    }
  }
  final digestBytes = Uint8List.fromList(md5.convert(pcmBytes).bytes);
  if (zeroMd5) {
    digestBytes.fillRange(0, 16, 0);
  } else if (corruptMd5) {
    digestBytes[0] ^= 0xFF;
  }

  final out = BytesBuilder(copy: false);

  if (prependId3) {
    // 10-byte ID3v2.3 header with 0 payload size
    out.add(Uint8List.fromList(<int>[0x49, 0x44, 0x33, 3, 0, 0, 0, 0, 0, 0]));
  }

  // "fLaC"
  out.add(<int>[0x66, 0x4C, 0x61, 0x43]);

  // STREAMINFO metadata block header (isLast = 1, type = 0, len = 34)
  out.add(<int>[0x80, 0x00, 0x00, 34]);

  final si = Uint8List(34);
  si[0] = (blockSize >> 8) & 0xFF;
  si[1] = blockSize & 0xFF;
  si[2] = (blockSize >> 8) & 0xFF;
  si[3] = blockSize & 0xFF;
  // min/max frame size = 0 (unknown)
  si[10] = (sampleRate >> 12) & 0xFF;
  si[11] = (sampleRate >> 4) & 0xFF;
  si[12] = ((sampleRate & 0x0F) << 4) |
      (((chCount - 1) & 0x07) << 1) |
      (((bitDepth - 1) >> 4) & 0x01);
  si[13] = (((bitDepth - 1) & 0x0F) << 4) | ((totalSamples >> 32) & 0x0F);
  si[14] = (totalSamples >> 24) & 0xFF;
  si[15] = (totalSamples >> 16) & 0xFF;
  si[16] = (totalSamples >> 8) & 0xFF;
  si[17] = totalSamples & 0xFF;
  si.setRange(18, 34, digestBytes);
  out.add(si);

  // Encode audio frames
  var frameIndex = 0;
  var samplePos = 0;
  while (samplePos < totalSamples) {
    final curBlock = math.min(blockSize, totalSamples - samplePos);
    final frameBytes = _encodeSingleVerbatimFrame(
      channels: channels,
      sampleOffset: samplePos,
      blockSize: curBlock,
      sampleRate: sampleRate,
      bitDepth: bitDepth,
      frameNumber: frameIndex,
      useMidSide: useMidSide && chCount == 2,
    );
    out.add(frameBytes);
    samplePos += curBlock;
    frameIndex++;
  }

  return out.takeBytes();
}

Uint8List _encodeSingleVerbatimFrame({
  required List<Int32List> channels,
  required int sampleOffset,
  required int blockSize,
  required int sampleRate,
  required int bitDepth,
  required int frameNumber,
  required bool useMidSide,
}) {
  final bw = _BitWriter();

  // Sync (14 bits: 0x3FFE) + reserved (0) + fixed blocking strategy (0)
  bw.writeBits(0xFFF8, 16);

  // Block size code (use 7 = 16-bit explicit blocksize-1 for any arbitrary size)
  final bsCode = blockSize == 4096 ? 12 : 7;
  // Sample rate code: 0 = from STREAMINFO
  bw.writeBits((bsCode << 4) | 0, 8);

  // Channel assignment & sample size (0 = from STREAMINFO) & reserved 0
  final chAssign = useMidSide ? 10 : (channels.length - 1);
  bw.writeBits((chAssign << 4) | 0, 8);

  // UTF-8 coded frame number
  _writeUtf8Number(bw, frameNumber);

  if (bsCode == 7) {
    bw.writeBits(blockSize - 1, 16);
  }

  // CRC-8 over header bytes so far
  final hdrBytes = bw.snapshotBytes();
  final crc8 = FlacBitstreamDecoder.computeCrc8(hdrBytes, 0, hdrBytes.length);
  bw.writeBits(crc8, 8);

  // Prepare channel data (apply Mid/Side if requested)
  final subData = <Int32List>[];
  final subBps = <int>[];
  if (useMidSide) {
    final mid = Int32List(blockSize);
    final side = Int32List(blockSize);
    final l = channels[0];
    final r = channels[1];
    for (var i = 0; i < blockSize; i++) {
      final lv = l[sampleOffset + i];
      final rv = r[sampleOffset + i];
      mid[i] = (lv + rv) >> 1;
      side[i] = lv - rv;
    }
    subData.add(mid);
    subData.add(side);
    subBps.add(bitDepth);
    subBps.add(bitDepth + 1);
  } else {
    for (var ch = 0; ch < channels.length; ch++) {
      subData.add(
        Int32List.sublistView(
          channels[ch],
          sampleOffset,
          sampleOffset + blockSize,
        ),
      );
      subBps.add(bitDepth);
    }
  }

  // Write VERBATIM subframes (0 pad + type 000001 + wasted=0 => 0x02)
  for (var ch = 0; ch < subData.length; ch++) {
    bw.writeBits(0x02, 8);
    final bps = subBps[ch];
    final buf = subData[ch];
    for (var i = 0; i < blockSize; i++) {
      bw.writeSignedBits(buf[i], bps);
    }
  }

  bw.alignZero();
  final frameBody = bw.snapshotBytes();
  final crc16 = FlacBitstreamDecoder.computeCrc16(
    frameBody,
    0,
    frameBody.length,
  );
  bw.writeBits(crc16, 16);
  return bw.takeBytes();
}

void _writeUtf8Number(_BitWriter bw, int value) {
  if (value < 0x80) {
    bw.writeBits(value, 8);
  } else if (value < 0x800) {
    bw.writeBits(0xC0 | (value >> 6), 8);
    bw.writeBits(0x80 | (value & 0x3F), 8);
  } else if (value < 0x10000) {
    bw.writeBits(0xE0 | (value >> 12), 8);
    bw.writeBits(0x80 | ((value >> 6) & 0x3F), 8);
    bw.writeBits(0x80 | (value & 0x3F), 8);
  } else {
    bw.writeBits(0xF0 | (value >> 18), 8);
    bw.writeBits(0x80 | ((value >> 12) & 0x3F), 8);
    bw.writeBits(0x80 | ((value >> 6) & 0x3F), 8);
    bw.writeBits(0x80 | (value & 0x3F), 8);
  }
}

class _BitWriter {
  final BytesBuilder _bytes = BytesBuilder(copy: false);
  int _cur = 0;
  int _bitCount = 0;

  void writeBits(int value, int count) {
    for (var i = count - 1; i >= 0; i--) {
      _cur = (_cur << 1) | ((value >> i) & 1);
      _bitCount++;
      if (_bitCount == 8) {
        _bytes.addByte(_cur & 0xFF);
        _cur = 0;
        _bitCount = 0;
      }
    }
  }

  void writeSignedBits(int value, int count) {
    final mask = (1 << count) - 1;
    writeBits(value & mask, count);
  }

  void alignZero() {
    if (_bitCount > 0) {
      _cur <<= (8 - _bitCount);
      _bytes.addByte(_cur & 0xFF);
      _cur = 0;
      _bitCount = 0;
    }
  }

  Uint8List snapshotBytes() => Uint8List.fromList(_bytes.toBytes());
  Uint8List takeBytes() => _bytes.takeBytes();
}

/// Deterministic wideband white-noise + harmonics generator in `[-1.0, 1.0]`.
Float64List _generateWidebandSignal({
  required int sampleRate,
  required int length,
  int seed = 42,
}) {
  final rng = math.Random(seed);
  final out = Float64List(length);
  for (var i = 0; i < length; i++) {
    final t = i / sampleRate;
    final noise = (rng.nextDouble() * 2.0 - 1.0) * 0.35;
    final tone = 0.25 * math.sin(2.0 * math.pi * 440.0 * t) +
        0.15 * math.sin(2.0 * math.pi * 6000.0 * t) +
        0.12 * math.sin(2.0 * math.pi * 12500.0 * t);
    out[i] = (noise + tone).clamp(-0.98, 0.98);
  }
  return out;
}

/// Applies a sharp Blackman-windowed sinc brick-wall low-pass FIR filter at
/// [cutoffHz] (stopband attenuation > 70 dB) to simulate a lossy/upsampled cliff.
Float64List _applyBrickWallLowPass({
  required Float64List input,
  required int sampleRate,
  required double cutoffHz,
  int halfTaps = 96,
}) {
  final taps = halfTaps * 2 + 1;
  final kernel = Float64List(taps);
  final fcNorm = cutoffHz / sampleRate;
  var sum = 0.0;
  for (var n = 0; n < taps; n++) {
    final m = n - halfTaps;
    final sinc = m == 0
        ? 2.0 * fcNorm
        : math.sin(2.0 * math.pi * fcNorm * m) / (math.pi * m);
    final w = 0.42 -
        0.5 * math.cos(2.0 * math.pi * n / (taps - 1)) +
        0.08 * math.cos(4.0 * math.pi * n / (taps - 1));
    final v = sinc * w;
    kernel[n] = v;
    sum += v;
  }
  for (var n = 0; n < taps; n++) {
    kernel[n] /= sum;
  }

  final out = Float64List(input.length);
  for (var i = halfTaps; i < input.length - halfTaps; i++) {
    var acc = 0.0;
    for (var k = -halfTaps; k <= halfTaps; k++) {
      acc += input[i + k] * kernel[k + halfTaps];
    }
    out[i] = acc.clamp(-0.98, 0.98);
  }
  return out;
}

/// Applies a gentle 2nd-order (-12 dB/octave) low-pass filter starting at
/// [cornerHz] to simulate natural acoustic/analog high-frequency roll-off.
Float64List _applyGentleNaturalRollOff({
  required Float64List input,
  required int sampleRate,
  required double cornerHz,
}) {
  // Two cascaded 1-pole RC low-pass filters (-6 dB/oct each = -12 dB/oct total)
  final dt = 1.0 / sampleRate;
  final rc = 1.0 / (2.0 * math.pi * cornerHz);
  final alpha = dt / (rc + dt);

  final stage1 = Float64List(input.length);
  var y1 = 0.0;
  for (var i = 0; i < input.length; i++) {
    y1 += alpha * (input[i] - y1);
    stage1[i] = y1;
  }
  final stage2 = Float64List(input.length);
  var y2 = 0.0;
  for (var i = 0; i < input.length; i++) {
    y2 += alpha * (stage1[i] - y2);
    stage2[i] = y2;
  }
  return stage2;
}

Int32List _quantizeFloatToInt(Float64List samples, int bitDepth) {
  final maxPos = (1 << (bitDepth - 1)) - 1;
  final out = Int32List(samples.length);
  for (var i = 0; i < samples.length; i++) {
    out[i] = (samples[i] * maxPos).round().clamp(-maxPos - 1, maxPos);
  }
  return out;
}

void main() {
  group('FLAC Audio Authenticity & Integrity Analyzer', () {
    test(
      '1. Authentic 44.1 kHz / 16-bit full-bandwidth FLAC passes Fast & Full MD5',
      () async {
        const sr = 44100;
        const len = sr * 2; // 2 seconds (~42 overlapping 4096-pt FFT frames)
        final leftF = _generateWidebandSignal(sampleRate: sr, length: len, seed: 1);
        final rightF = _generateWidebandSignal(sampleRate: sr, length: len, seed: 2);
        final flacBytes = _encodeTestFlac(
          channels: <Int32List>[
            _quantizeFloatToInt(leftF, 16),
            _quantizeFloatToInt(rightF, 16),
          ],
          sampleRate: sr,
          bitDepth: 16,
          useMidSide: true,
        );

        final analyzer = FlacAuthenticityAnalyzer(enablePersistence: false);
        final fastRes = await analyzer.analyzeBytes(
          flacBytes,
          mode: FlacIntegrityMode.fast,
        );
        expect(fastRes.status, FlacAuthenticityStatus.authentic);
        expect(fastRes.sampleRate, 44100);
        expect(fastRes.containerBitDepth, 16);
        expect(fastRes.effectiveBitDepth, 16);
        expect(fastRes.channels, 2);
        expect(fastRes.md5Status, FlacMd5Status.skipped);
        expect(fastRes.confidence, greaterThanOrEqualTo(0.85));
        expect(fastRes.bandEnergiesDb, isNotEmpty);

        final fullRes = await analyzer.analyzeBytes(
          flacBytes,
          mode: FlacIntegrityMode.full,
        );
        expect(fullRes.status, FlacAuthenticityStatus.authentic);
        expect(fullRes.md5Status, FlacMd5Status.verified);
      },
    );

    test(
      '2. Sharp brick-wall cutoffs at 16 kHz, 18.5 kHz, and 20 kHz detect lossy_transcode',
      () async {
        const sr = 44100;
        const len = sr * 2;
        final rawL = _generateWidebandSignal(sampleRate: sr, length: len, seed: 10);
        final rawR = _generateWidebandSignal(sampleRate: sr, length: len, seed: 11);
        final analyzer = FlacAuthenticityAnalyzer(enablePersistence: false);

        for (final targetCutoff in const <double>[16000.0, 18500.0, 20000.0]) {
          final filtL = _applyBrickWallLowPass(
            input: rawL,
            sampleRate: sr,
            cutoffHz: targetCutoff,
          );
          final filtR = _applyBrickWallLowPass(
            input: rawR,
            sampleRate: sr,
            cutoffHz: targetCutoff,
          );
          final flacBytes = _encodeTestFlac(
            channels: <Int32List>[
              _quantizeFloatToInt(filtL, 16),
              _quantizeFloatToInt(filtR, 16),
            ],
            sampleRate: sr,
            bitDepth: 16,
          );

          final res = await analyzer.analyzeBytes(flacBytes);
          expect(
            res.status,
            FlacAuthenticityStatus.lossyTranscode,
            reason: 'Cutoff $targetCutoff Hz should be classified lossyTranscode',
          );
          expect(res.estimatedCutoffHz, isNotNull);
          expect(
            (res.estimatedCutoffHz! - targetCutoff).abs(),
            lessThanOrEqualTo(1000.0),
            reason:
                'Estimated cutoff ${res.estimatedCutoffHz} should be within 1 kHz of $targetCutoff',
          );
        }
      },
    );

    test(
      '3. 96 kHz Hi-Res brick-walled at 22 kHz detects upsampled_hires, while true 96 kHz is authentic',
      () async {
        const sr = 96000;
        const len = sr * 1; // 96000 samples (> 20 overlapping 8192-pt FFT frames)
        final rawL = _generateWidebandSignal(sampleRate: sr, length: len, seed: 20);
        final rawR = _generateWidebandSignal(sampleRate: sr, length: len, seed: 21);
        final analyzer = FlacAuthenticityAnalyzer(enablePersistence: false);

        // Upsampled CD (brick-walled at 22 kHz inside 96 kHz container)
        final cdFiltL = _applyBrickWallLowPass(
          input: rawL,
          sampleRate: sr,
          cutoffHz: 22000.0,
          halfTaps: 160,
        );
        final cdFiltR = _applyBrickWallLowPass(
          input: rawR,
          sampleRate: sr,
          cutoffHz: 22000.0,
          halfTaps: 160,
        );
        final upsampledBytes = _encodeTestFlac(
          channels: <Int32List>[
            _quantizeFloatToInt(cdFiltL, 24),
            _quantizeFloatToInt(cdFiltR, 24),
          ],
          sampleRate: sr,
          bitDepth: 24,
        );

        final upsampledRes = await analyzer.analyzeBytes(upsampledBytes);
        expect(upsampledRes.status, FlacAuthenticityStatus.upsampledHires);
        expect(upsampledRes.sampleRate, 96000);
        expect(upsampledRes.estimatedCutoffHz, inInclusiveRange(21000.0, 23500.0));
        expect(upsampledRes.flags, contains('upsampled_cd_to_hires'));

        // Genuine 96 kHz / 24-bit full-bandwidth master
        final trueHiResBytes = _encodeTestFlac(
          channels: <Int32List>[
            _quantizeFloatToInt(rawL, 24),
            _quantizeFloatToInt(rawR, 24),
          ],
          sampleRate: sr,
          bitDepth: 24,
        );
        final trueRes = await analyzer.analyzeBytes(trueHiResBytes);
        expect(trueRes.status, FlacAuthenticityStatus.authentic);
        expect(trueRes.effectiveBitDepth, 24);
        expect(trueRes.flags, contains('verified_hires_ultrasonic_content'));
      },
    );

    test(
      '4. 16-bit PCM zero-padded into 24-bit container detects fake_bit_depth',
      () async {
        const sr = 44100;
        const len = sr * 2;
        final rawL = _generateWidebandSignal(sampleRate: sr, length: len, seed: 30);
        final rawR = _generateWidebandSignal(sampleRate: sr, length: len, seed: 31);
        final q16L = _quantizeFloatToInt(rawL, 16);
        final q16R = _quantizeFloatToInt(rawR, 16);

        // Shift left by 8 bits -> lowest 8 bits permanently zero inside 24-bit container
        final padded24L = Int32List(len);
        final padded24R = Int32List(len);
        for (var i = 0; i < len; i++) {
          padded24L[i] = q16L[i] << 8;
          padded24R[i] = q16R[i] << 8;
        }

        final flacBytes = _encodeTestFlac(
          channels: <Int32List>[padded24L, padded24R],
          sampleRate: sr,
          bitDepth: 24,
        );

        final analyzer = FlacAuthenticityAnalyzer(enablePersistence: false);
        final res = await analyzer.analyzeBytes(flacBytes);
        expect(res.status, FlacAuthenticityStatus.fakeBitDepth);
        expect(res.containerBitDepth, 24);
        expect(res.effectiveBitDepth, 16);
        expect(res.flags, contains('zero_padded_24bit_to_16bit'));
      },
    );

    test(
      '5. Gentle natural acoustic roll-off (-12 dB/oct above 12 kHz) is NOT flagged as lossy_transcode',
      () async {
        const sr = 44100;
        const len = sr * 2;
        final rawL = _generateWidebandSignal(sampleRate: sr, length: len, seed: 40);
        final rawR = _generateWidebandSignal(sampleRate: sr, length: len, seed: 41);
        final softL = _applyGentleNaturalRollOff(
          input: rawL,
          sampleRate: sr,
          cornerHz: 12000.0,
        );
        final softR = _applyGentleNaturalRollOff(
          input: rawR,
          sampleRate: sr,
          cornerHz: 12000.0,
        );

        final flacBytes = _encodeTestFlac(
          channels: <Int32List>[
            _quantizeFloatToInt(softL, 16),
            _quantizeFloatToInt(softR, 16),
          ],
          sampleRate: sr,
          bitDepth: 16,
        );

        final analyzer = FlacAuthenticityAnalyzer(enablePersistence: false);
        final res = await analyzer.analyzeBytes(flacBytes);
        expect(res.status, isNot(FlacAuthenticityStatus.lossyTranscode));
        expect(res.status, isNot(FlacAuthenticityStatus.corrupted));
      },
    );

    test(
      '6. Edge cases: silent track, truncated header, CRC corruption, MD5 mismatch, unset MD5, leading ID3v2',
      () async {
        final analyzer = FlacAuthenticityAnalyzer(enablePersistence: false);

        // 6a. Silent track -> inconclusive without throwing
        final silentFlac = _encodeTestFlac(
          channels: <Int32List>[Int32List(44100), Int32List(44100)],
          sampleRate: 44100,
          bitDepth: 16,
        );
        final silentRes = await analyzer.analyzeBytes(silentFlac);
        expect(silentRes.status, FlacAuthenticityStatus.inconclusive);
        expect(silentRes.flags, contains('insufficient_active_audio'));

        // 6b. Very short track (< 1 FFT frame of 4096 samples) -> inconclusive
        final shortSignal = _generateWidebandSignal(
          sampleRate: 44100,
          length: 1024,
          seed: 50,
        );
        final shortFlac = _encodeTestFlac(
          channels: <Int32List>[_quantizeFloatToInt(shortSignal, 16)],
          sampleRate: 44100,
          bitDepth: 16,
          blockSize: 1024,
        );
        final shortRes = await analyzer.analyzeBytes(shortFlac);
        expect(shortRes.status, FlacAuthenticityStatus.inconclusive);

        // 6c. Truncated header -> corrupted without throwing
        final truncRes = await analyzer.analyzeBytes(
          Uint8List.fromList(<int>[0x66, 0x4C, 0x61, 0x43, 0x80, 0x00]),
        );
        expect(truncRes.status, FlacAuthenticityStatus.corrupted);

        // 6d. Corrupt frame byte (CRC-16 mismatch) -> corrupted
        final goodSignal = _generateWidebandSignal(
          sampleRate: 44100,
          length: 44100,
          seed: 51,
        );
        final validFlac = _encodeTestFlac(
          channels: <Int32List>[_quantizeFloatToInt(goodSignal, 16)],
          sampleRate: 44100,
          bitDepth: 16,
        );
        final corruptFlac = Uint8List.fromList(validFlac);
        corruptFlac[corruptFlac.length - 5] ^= 0x55;
        final corruptRes = await analyzer.analyzeBytes(corruptFlac);
        expect(corruptRes.status, FlacAuthenticityStatus.corrupted);

        // 6e. Full MD5 mismatch -> corrupted with md5Status == mismatch
        final badMd5Flac = _encodeTestFlac(
          channels: <Int32List>[_quantizeFloatToInt(goodSignal, 16)],
          sampleRate: 44100,
          bitDepth: 16,
          corruptMd5: true,
        );
        final badMd5Res = await analyzer.analyzeBytes(
          badMd5Flac,
          mode: FlacIntegrityMode.full,
        );
        expect(badMd5Res.status, FlacAuthenticityStatus.corrupted);
        expect(badMd5Res.md5Status, FlacMd5Status.mismatch);

        // 6f. All-zero MD5 (streamed/piped FLAC) + leading ID3v2 -> NOT corrupted
        final unsetMd5Flac = _encodeTestFlac(
          channels: <Int32List>[_quantizeFloatToInt(goodSignal, 16)],
          sampleRate: 44100,
          bitDepth: 16,
          zeroMd5: true,
          prependId3: true,
        );
        final unsetRes = await analyzer.analyzeBytes(
          unsetMd5Flac,
          mode: FlacIntegrityMode.full,
        );
        expect(unsetRes.status, FlacAuthenticityStatus.authentic);
        expect(unsetRes.md5Status, FlacMd5Status.unset);
        expect(unsetRes.flags, contains('md5_unset'));
        expect(unsetRes.flags, contains('leading_id3v2_tag'));
      },
    );

    test(
      '7. Stereo out-of-phase HF content is preserved (no mono mixdown cancellation)',
      () async {
        const sr = 44100;
        const len = sr * 2;
        final sig = _generateWidebandSignal(sampleRate: sr, length: len, seed: 60);
        final inv = Float64List(len);
        for (var i = 0; i < len; i++) {
          inv[i] = -sig[i]; // L + R == 0 everywhere!
        }

        final flacBytes = _encodeTestFlac(
          channels: <Int32List>[
            _quantizeFloatToInt(sig, 16),
            _quantizeFloatToInt(inv, 16),
          ],
          sampleRate: sr,
          bitDepth: 16,
        );

        final analyzer = FlacAuthenticityAnalyzer(enablePersistence: false);
        final res = await analyzer.analyzeBytes(flacBytes);
        expect(res.status, FlacAuthenticityStatus.authentic);
      },
    );

    test(
      '8. Disk file analysis, stat-keyed caching, invalidation, and batch cancellation',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('skift_flac_test_');
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });

        const sr = 44100;
        const len = sr * 1;
        final sig = _generateWidebandSignal(sampleRate: sr, length: len, seed: 70);
        final authBytes = _encodeTestFlac(
          channels: <Int32List>[_quantizeFloatToInt(sig, 16)],
          sampleRate: sr,
          bitDepth: 16,
        );
        final transcodeBytes = _encodeTestFlac(
          channels: <Int32List>[
            _quantizeFloatToInt(
              _applyBrickWallLowPass(
                input: sig,
                sampleRate: sr,
                cutoffHz: 16000.0,
              ),
              16,
            ),
          ],
          sampleRate: sr,
          bitDepth: 16,
        );

        final fileA = File('${tempDir.path}${Platform.pathSeparator}track_a.flac');
        final fileB = File('${tempDir.path}${Platform.pathSeparator}track_b.flac');
        await fileA.writeAsBytes(authBytes, flush: true);
        await fileB.writeAsBytes(transcodeBytes, flush: true);

        final analyzer = FlacAuthenticityAnalyzer(
          maxConcurrent: 2,
          enablePersistence: false,
        );

        // Batch scan
        final progressEvents = <int>[];
        final batchResults = await analyzer.analyzeBatch(
          <String>[fileA.path, fileB.path],
          onProgress: (completed, total, path, result) {
            progressEvents.add(completed);
          },
        );
        expect(batchResults.length, 2);
        expect(batchResults[fileA.path]?.status, FlacAuthenticityStatus.authentic);
        expect(
          batchResults[fileB.path]?.status,
          FlacAuthenticityStatus.lossyTranscode,
        );
        expect(progressEvents, containsAll(<int>[1, 2]));

        // Cache hit returns identical timestamp
        final cachedAgain = await analyzer.analyzeFile(fileA.path);
        expect(
          cachedAgain.analyzedAtEpochMs,
          batchResults[fileA.path]!.analyzedAtEpochMs,
        );

        // Overwrite fileA with transcode content (different size/mtime) -> cache invalidates
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await fileA.writeAsBytes(transcodeBytes, flush: true);
        final afterModify = await analyzer.analyzeFile(fileA.path);
        expect(afterModify.status, FlacAuthenticityStatus.lossyTranscode);

        // JSON serialization round-trip preserves API contract fields
        final json = afterModify.toJson();
        expect(json['status'], 'lossy_transcode');
        expect(json['sampleRate'], 44100);
        expect(json['containerBitDepth'], 16);
        final restored = FlacAuthenticityResult.fromJson(json);
        expect(restored.status, afterModify.status);
        expect(restored.md5Status, afterModify.md5Status);

        // Pre-cancelled token aborts cleanly
        final cancelToken = FlacAnalysisCancelToken()..cancel();
        expect(
          () => analyzer.analyzeFile(
            fileB.path,
            forceRefresh: true,
            cancelToken: cancelToken,
          ),
          throwsA(isA<FlacAnalysisCancelledException>()),
        );
      },
    );

    test(
      '10. Valid FLAC with trailing ID3v1 tag or zero padding passes Full MD5 Check cleanly',
      () async {
        const sr = 44100;
        const len = sr * 2;
        final leftF =
            _generateWidebandSignal(sampleRate: sr, length: len, seed: 77);
        final rightF =
            _generateWidebandSignal(sampleRate: sr, length: len, seed: 78);
        final baseFlac = _encodeTestFlac(
          channels: <Int32List>[
            _quantizeFloatToInt(leftF, 16),
            _quantizeFloatToInt(rightF, 16),
          ],
          sampleRate: sr,
          bitDepth: 16,
        );

        // Append a 128-byte ID3v1 footer ("TAG...")
        final id3v1 = Uint8List(128);
        id3v1[0] = 0x54; // 'T'
        id3v1[1] = 0x41; // 'A'
        id3v1[2] = 0x47; // 'G'
        final flacWithId3v1 = Uint8List(baseFlac.length + id3v1.length)
          ..setRange(0, baseFlac.length, baseFlac)
          ..setRange(baseFlac.length, baseFlac.length + id3v1.length, id3v1);

        // Append 512 bytes of zero padding
        final flacWithZeros = Uint8List(baseFlac.length + 512)
          ..setRange(0, baseFlac.length, baseFlac);

        final analyzer = FlacAuthenticityAnalyzer(enablePersistence: false);
        final resId3 = await analyzer.analyzeBytes(
          flacWithId3v1,
          mode: FlacIntegrityMode.full,
        );
        expect(resId3.status, FlacAuthenticityStatus.authentic);
        expect(resId3.md5Status, FlacMd5Status.verified);
        expect(resId3.flags, contains('trailing_id3v1_tag'));

        final resZeros = await analyzer.analyzeBytes(
          flacWithZeros,
          mode: FlacIntegrityMode.full,
        );
        expect(resZeros.status, FlacAuthenticityStatus.authentic);
        expect(resZeros.md5Status, FlacMd5Status.verified);
        expect(resZeros.flags, contains('trailing_zero_padding'));
      },
    );
  });
}
