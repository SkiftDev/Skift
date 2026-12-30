import 'dart:math' as math;
import 'dart:typed_data';

import 'flac_authenticity_models.dart';

/// Pure-Dart DSP spectral analyzer using stereo-safe Welch PSD (50%-overlapping
/// Hann-windowed radix-2 FFTs) to distinguish genuine lossless audio from
/// brick-wall lossy transcodes, upsampled Hi-Res masters, fake 24-bit padding,
/// and natural acoustic roll-off.
class FlacSpectralAnalyzer {
  FlacSpectralAnalyzer._();

  static const double _kSilentSegmentRmsDb = -45.0;
  static const double _kMinPower = 1e-18;
  static const double _kBandStepHz = 500.0;

  /// Classifies a decoded FLAC stream report into a complete
  /// [FlacAuthenticityResult].
  static FlacAuthenticityResult classifyDecodeReport(
    FlacDecodeReport decodeReport, {
    FlacIntegrityMode mode = FlacIntegrityMode.fast,
    int? analyzedAtEpochMs,
  }) {
    final nowMs = analyzedAtEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    final info = decodeReport.streamInfo;
    final flags = <String>[...decodeReport.flags];

    if (info == null || decodeReport.isCorrupted) {
      return FlacAuthenticityResult(
        status: FlacAuthenticityStatus.corrupted,
        flags: List<String>.unmodifiable(flags),
        estimatedCutoffHz: null,
        confidence: 1.0,
        sampleRate: info?.sampleRate ?? 0,
        containerBitDepth: info?.bitDepth ?? 0,
        effectiveBitDepth: decodeReport.effectiveBitDepth,
        channels: info?.channels ?? 0,
        md5Status: decodeReport.md5Status,
        integrityMode: mode,
        analyzedAtEpochMs: nowMs,
        errorDetail: decodeReport.errorDetail ?? 'FLAC integrity check failed.',
      );
    }

    return analyzeSegments(
      segments: decodeReport.segments,
      sampleRate: info.sampleRate,
      containerBitDepth: info.bitDepth,
      effectiveBitDepth: decodeReport.effectiveBitDepth,
      channels: info.channels,
      md5Status: decodeReport.md5Status,
      integrityMode: mode,
      initialFlags: flags,
      analyzedAtEpochMs: nowMs,
    );
  }

  /// Runs spectral cutoff & bit-depth classification directly on decoded
  /// multi-channel PCM segments (usable both after FLAC decode and in direct
  /// DSP unit tests).
  static FlacAuthenticityResult analyzeSegments({
    required List<DecodedPcmSegment> segments,
    required int sampleRate,
    required int containerBitDepth,
    required int? effectiveBitDepth,
    required int channels,
    FlacMd5Status md5Status = FlacMd5Status.skipped,
    FlacIntegrityMode integrityMode = FlacIntegrityMode.fast,
    List<String> initialFlags = const <String>[],
    int? analyzedAtEpochMs,
  }) {
    final nowMs = analyzedAtEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    final flags = <String>[...initialFlags];

    // Check fake bit-depth padding (e.g. 16-bit PCM zero-padded into 24/32-bit).
    final hasFakeBitDepth = effectiveBitDepth != null &&
        containerBitDepth >= 24 &&
        effectiveBitDepth <= containerBitDepth - 4;
    if (hasFakeBitDepth) {
      flags.add('zero_padded_${containerBitDepth}bit_to_${effectiveBitDepth}bit');
    }

    if (sampleRate < 32000) {
      flags.add('low_sample_rate_master');
      return FlacAuthenticityResult(
        status: hasFakeBitDepth
            ? FlacAuthenticityStatus.fakeBitDepth
            : FlacAuthenticityStatus.inconclusive,
        flags: List<String>.unmodifiable(flags),
        estimatedCutoffHz: sampleRate / 2.0,
        confidence: hasFakeBitDepth ? 0.95 : 0.40,
        sampleRate: sampleRate,
        containerBitDepth: containerBitDepth,
        effectiveBitDepth: effectiveBitDepth,
        channels: channels,
        md5Status: md5Status,
        integrityMode: integrityMode,
        analyzedAtEpochMs: nowMs,
      );
    }

    final fftSize = selectFftSize(sampleRate);
    final activeSegments = <DecodedPcmSegment>[];
    for (final seg in segments) {
      if (seg.sampleCount < fftSize || seg.channels.isEmpty) continue;
      final rmsDb = _computeSegmentMaxChannelRmsDb(seg);
      if (rmsDb >= _kSilentSegmentRmsDb) {
        activeSegments.add(seg);
      }
    }

    if (activeSegments.isEmpty) {
      flags.add('insufficient_active_audio');
      return FlacAuthenticityResult(
        status: FlacAuthenticityStatus.inconclusive,
        flags: List<String>.unmodifiable(flags),
        estimatedCutoffHz: null,
        confidence: 0.25,
        sampleRate: sampleRate,
        containerBitDepth: containerBitDepth,
        effectiveBitDepth: effectiveBitDepth,
        channels: channels,
        md5Status: md5Status,
        integrityMode: integrityMode,
        analyzedAtEpochMs: nowMs,
      );
    }

    // Compute stereo-safe Welch PSD (50% overlapping Hann windows, max across channels).
    final psd = _computeWelchPsd(
      segments: activeSegments,
      sampleRate: sampleRate,
      fftSize: fftSize,
    );

    if (psd.totalFrames == 0) {
      flags.add('insufficient_fft_frames');
      return FlacAuthenticityResult(
        status: FlacAuthenticityStatus.inconclusive,
        flags: List<String>.unmodifiable(flags),
        estimatedCutoffHz: null,
        confidence: 0.25,
        sampleRate: sampleRate,
        containerBitDepth: containerBitDepth,
        effectiveBitDepth: effectiveBitDepth,
        channels: channels,
        md5Status: md5Status,
        integrityMode: integrityMode,
        analyzedAtEpochMs: nowMs,
      );
    }

    final nyquist = sampleRate / 2.0;
    final bandCount = (nyquist / _kBandStepHz).floor();
    final bandFreqs = List<double>.generate(
      bandCount,
      (b) => (b + 0.5) * _kBandStepHz,
      growable: false,
    );
    final bandDb = _aggregateBandEnergiesDb(
      psd: psd,
      sampleRate: sampleRate,
      fftSize: fftSize,
      bandCount: bandCount,
    );

    // Compact UI summary: 1 kHz steps up to min(nyquist, 48 kHz)
    final uiSummary = _buildCompactUiBands(bandFreqs, bandDb, nyquist);

    // Mid-high reference band: 10.0 kHz .. 14.0 kHz
    final refDb = _meanBandRange(bandDb, 10000.0, 14000.0);
    if (refDb < -82.0) {
      flags.add('low_midhigh_energy');
      return FlacAuthenticityResult(
        status: hasFakeBitDepth
            ? FlacAuthenticityStatus.fakeBitDepth
            : FlacAuthenticityStatus.inconclusive,
        flags: List<String>.unmodifiable(flags),
        estimatedCutoffHz: null,
        confidence: hasFakeBitDepth ? 0.90 : 0.35,
        sampleRate: sampleRate,
        containerBitDepth: containerBitDepth,
        effectiveBitDepth: effectiveBitDepth,
        channels: channels,
        md5Status: md5Status,
        bandEnergiesDb: uiSummary.energiesDb,
        bandFrequenciesHz: uiSummary.frequenciesHz,
        integrityMode: integrityMode,
        analyzedAtEpochMs: nowMs,
      );
    }

    // Search for a sharp brick-wall shelf between 14.5 kHz and min(nyquist - 1 kHz, 26 kHz).
    final shelf = _detectBrickWallShelf(
      bandDb: bandDb,
      bandFreqs: bandFreqs,
      refDb: refDb,
      nyquist: nyquist,
      sampleRate: sampleRate,
    );

    final isHiResContainer = sampleRate >= 88200;

    if (shelf != null) {
      final fc = shelf.cutoffHz;
      final fcKhzLabel = (fc / 1000.0).round();

      if (isHiResContainer && fc >= 20800.0 && fc <= 25000.0) {
        flags.add('upsampled_cd_to_hires');
        flags.add('brickwall_cutoff_${fcKhzLabel}khz');
        return FlacAuthenticityResult(
          status: FlacAuthenticityStatus.upsampledHires,
          flags: List<String>.unmodifiable(flags),
          estimatedCutoffHz: fc,
          confidence: shelf.confidence,
          sampleRate: sampleRate,
          containerBitDepth: containerBitDepth,
          effectiveBitDepth: effectiveBitDepth,
          channels: channels,
          md5Status: md5Status,
          bandEnergiesDb: uiSummary.energiesDb,
          bandFrequenciesHz: uiSummary.frequenciesHz,
          integrityMode: integrityMode,
          analyzedAtEpochMs: nowMs,
        );
      }

      if (fc < 20800.0) {
        flags.add('brickwall_cutoff_${fcKhzLabel}khz');
        if (fc <= 16750.0) {
          flags.add('suspected_128kbps_transcode');
        } else if (fc <= 19300.0) {
          flags.add('suspected_192_256kbps_transcode');
        } else {
          flags.add('suspected_320kbps_or_opus_transcode');
        }
        // Calibrate confidence lower near 20 kHz where high-bitrate MP3/Opus
        // approaches CD Nyquist.
        final calibratedConf = fc >= 19500.0
            ? (shelf.confidence * 0.85).clamp(0.55, 0.88)
            : shelf.confidence;

        return FlacAuthenticityResult(
          status: FlacAuthenticityStatus.lossyTranscode,
          flags: List<String>.unmodifiable(flags),
          estimatedCutoffHz: fc,
          confidence: calibratedConf,
          sampleRate: sampleRate,
          containerBitDepth: containerBitDepth,
          effectiveBitDepth: effectiveBitDepth,
          channels: channels,
          md5Status: md5Status,
          bandEnergiesDb: uiSummary.energiesDb,
          bandFrequenciesHz: uiSummary.frequenciesHz,
          integrityMode: integrityMode,
          analyzedAtEpochMs: nowMs,
        );
      }
    }

    // No sharp brick-wall lossy shelf found.
    // Check fake bit-depth before declaring authentic.
    if (hasFakeBitDepth) {
      final upperReach = _estimateEffectiveUpperReach(bandDb, bandFreqs, refDb);
      return FlacAuthenticityResult(
        status: FlacAuthenticityStatus.fakeBitDepth,
        flags: List<String>.unmodifiable(flags),
        estimatedCutoffHz: upperReach,
        confidence: 0.96,
        sampleRate: sampleRate,
        containerBitDepth: containerBitDepth,
        effectiveBitDepth: effectiveBitDepth,
        channels: channels,
        md5Status: md5Status,
        bandEnergiesDb: uiSummary.energiesDb,
        bandFrequenciesHz: uiSummary.frequenciesHz,
        integrityMode: integrityMode,
        analyzedAtEpochMs: nowMs,
      );
    }

    // Evaluate upper-band presence near Nyquist (or > 24 kHz for Hi-Res).
    if (isHiResContainer) {
      final hiResUpperDb = _meanBandRange(
        bandDb,
        24000.0,
        math.min(nyquist - 1000.0, 40000.0),
      );
      final cdTopDb = _meanBandRange(bandDb, 19500.0, 21500.0);
      final dropAboveCd = cdTopDb - hiResUpperDb;

      if (hiResUpperDb > -85.0 && dropAboveCd < 24.0) {
        flags.add('verified_hires_ultrasonic_content');
        return FlacAuthenticityResult(
          status: FlacAuthenticityStatus.authentic,
          flags: List<String>.unmodifiable(flags),
          estimatedCutoffHz:
              _estimateEffectiveUpperReach(bandDb, bandFreqs, refDb),
          confidence: 0.93,
          sampleRate: sampleRate,
          containerBitDepth: containerBitDepth,
          effectiveBitDepth: effectiveBitDepth,
          channels: channels,
          md5Status: md5Status,
          bandEnergiesDb: uiSummary.energiesDb,
          bandFrequenciesHz: uiSummary.frequenciesHz,
          integrityMode: integrityMode,
          analyzedAtEpochMs: nowMs,
        );
      }

      // Hi-Res container with smooth roll-off above 20 kHz (e.g. analog tape
      // transferred at 96 kHz without a digital brick-wall filter).
      flags.add('natural_high_freq_rolloff');
      return FlacAuthenticityResult(
        status: FlacAuthenticityStatus.inconclusive,
        flags: List<String>.unmodifiable(flags),
        estimatedCutoffHz:
            _estimateEffectiveUpperReach(bandDb, bandFreqs, refDb),
        confidence: 0.55,
        sampleRate: sampleRate,
        containerBitDepth: containerBitDepth,
        effectiveBitDepth: effectiveBitDepth,
        channels: channels,
        md5Status: md5Status,
        bandEnergiesDb: uiSummary.energiesDb,
        bandFrequenciesHz: uiSummary.frequenciesHz,
        integrityMode: integrityMode,
        analyzedAtEpochMs: nowMs,
      );
    }

    // 44.1 / 48 kHz standard lossless evaluation.
    final nearNyquistStart = math.min(20250.0, nyquist - 1750.0);
    final nearNyquistEnd = math.min(21750.0, nyquist - 250.0);
    final nearNyquistDb = _meanBandRange(
      bandDb,
      nearNyquistStart,
      nearNyquistEnd,
    );
    final relativeDropToNyquist = refDb - nearNyquistDb;

    if (nearNyquistDb > -88.0 && relativeDropToNyquist <= 30.0) {
      flags.add('full_bandwidth_nyquist_extension');
      final conf = relativeDropToNyquist <= 18.0 ? 0.95 : 0.85;
      return FlacAuthenticityResult(
        status: FlacAuthenticityStatus.authentic,
        flags: List<String>.unmodifiable(flags),
        estimatedCutoffHz: nyquist,
        confidence: conf,
        sampleRate: sampleRate,
        containerBitDepth: containerBitDepth,
        effectiveBitDepth: effectiveBitDepth,
        channels: channels,
        md5Status: md5Status,
        bandEnergiesDb: uiSummary.energiesDb,
        bandFrequenciesHz: uiSummary.frequenciesHz,
        integrityMode: integrityMode,
        analyzedAtEpochMs: nowMs,
      );
    }

    // Smooth gradual acoustic roll-off without a brick-wall shelf -> never flag
    // as lossy transcode.
    flags.add('natural_high_freq_rolloff');
    return FlacAuthenticityResult(
      status: FlacAuthenticityStatus.inconclusive,
      flags: List<String>.unmodifiable(flags),
      estimatedCutoffHz: _estimateEffectiveUpperReach(bandDb, bandFreqs, refDb),
      confidence: 0.55,
      sampleRate: sampleRate,
      containerBitDepth: containerBitDepth,
      effectiveBitDepth: effectiveBitDepth,
      channels: channels,
      md5Status: md5Status,
      bandEnergiesDb: uiSummary.energiesDb,
      bandFrequenciesHz: uiSummary.frequenciesHz,
      integrityMode: integrityMode,
      analyzedAtEpochMs: nowMs,
    );
  }

  /// Chooses a power-of-two FFT size keeping bin spacing at ~10–12 Hz/bin.
  static int selectFftSize(int sampleRate) {
    if (sampleRate <= 48000) return 4096;
    if (sampleRate <= 96000) return 8192;
    return 16384;
  }

  static double _computeSegmentMaxChannelRmsDb(DecodedPcmSegment seg) {
    var maxRmsSq = 0.0;
    for (final ch in seg.channels) {
      final len = math.min(ch.length, seg.sampleCount);
      if (len == 0) continue;
      var sumSq = 0.0;
      for (var i = 0; i < len; i++) {
        final s = ch[i];
        sumSq += s * s;
      }
      final rmsSq = sumSq / len;
      if (rmsSq > maxRmsSq) maxRmsSq = rmsSq;
    }
    if (maxRmsSq <= _kMinPower) return -180.0;
    return 10.0 * math.log(maxRmsSq) / math.ln10;
  }

  static _WelchPsdResult _computeWelchPsd({
    required List<DecodedPcmSegment> segments,
    required int sampleRate,
    required int fftSize,
  }) {
    final halfBins = fftSize ~/ 2 + 1;
    final hop = fftSize ~/ 2;

    // Precompute Hann window and coherent amplitude normalization.
    final window = Float64List(fftSize);
    var winSum = 0.0;
    final twoPiOverNm1 = 2.0 * math.pi / (fftSize - 1);
    for (var n = 0; n < fftSize; n++) {
      final w = 0.5 * (1.0 - math.cos(twoPiOverNm1 * n));
      window[n] = w;
      winSum += w;
    }
    final normPower = (0.5 * winSum) * (0.5 * winSum);
    final invNormPower = 1.0 / normPower;

    final nyquist = sampleRate / 2.0;
    final bandCount = (nyquist / _kBandStepHz).floor();
    final binHz = sampleRate / fftSize;

    // Map each bin to its 500 Hz band index.
    final binToBand = Int32List(halfBins);
    final bandBinCounts = Int32List(bandCount);
    for (var k = 0; k < halfBins; k++) {
      final b = (k * binHz / _kBandStepHz).floor();
      if (b >= 0 && b < bandCount) {
        binToBand[k] = b;
        bandBinCounts[b]++;
      } else {
        binToBand[k] = -1;
      }
    }

    final accumPower = Float64List(halfBins);
    final frameBandPowerHistory = List<List<double>>.generate(
      bandCount,
      (_) => <double>[],
    );

    final real = Float64List(fftSize);
    final imag = Float64List(fftSize);
    final frameMaxBinPower = Float64List(halfBins);
    final frameBandSum = Float64List(bandCount);

    var totalFrames = 0;
    // Cap total FFT frames to keep worst-case latency low (~80 frames = ~4s at 4096/50%).
    const maxFrames = 96;

    for (final seg in segments) {
      if (totalFrames >= maxFrames) break;
      final nSamples = seg.sampleCount;
      final numPossible = ((nSamples - fftSize) ~/ hop) + 1;
      if (numPossible <= 0) continue;

      final framesForSeg = math.min(
        numPossible,
        math.max(12, maxFrames ~/ segments.length),
      );
      final strideFrames = math.max(1, numPossible ~/ framesForSeg);

      for (var fIdx = 0;
          fIdx < numPossible && totalFrames < maxFrames;
          fIdx += strideFrames) {
        final offset = fIdx * hop;
        if (offset + fftSize > nSamples) break;

        frameMaxBinPower.fillRange(0, halfBins, 0.0);

        for (final ch in seg.channels) {
          if (offset + fftSize > ch.length) continue;
          for (var i = 0; i < fftSize; i++) {
            real[i] = ch[offset + i] * window[i];
            imag[i] = 0.0;
          }
          fftInPlace(real, imag);

          for (var k = 0; k < halfBins; k++) {
            final p = (real[k] * real[k] + imag[k] * imag[k]) * invNormPower;
            if (p > frameMaxBinPower[k]) {
              frameMaxBinPower[k] = p;
            }
          }
        }

        frameBandSum.fillRange(0, bandCount, 0.0);
        for (var k = 0; k < halfBins; k++) {
          final p = frameMaxBinPower[k];
          accumPower[k] += p;
          final b = binToBand[k];
          if (b >= 0) {
            frameBandSum[b] += p;
          }
        }

        for (var b = 0; b < bandCount; b++) {
          final cnt = bandBinCounts[b];
          if (cnt > 0) {
            frameBandPowerHistory[b].add(frameBandSum[b] / cnt);
          }
        }

        totalFrames++;
      }
    }

    if (totalFrames > 0) {
      final invFrames = 1.0 / totalFrames;
      for (var k = 0; k < halfBins; k++) {
        accumPower[k] *= invFrames;
      }
    }

    return _WelchPsdResult(
      meanBinPower: accumPower,
      frameBandPowerHistory: frameBandPowerHistory,
      totalFrames: totalFrames,
    );
  }

  static List<double> _aggregateBandEnergiesDb({
    required _WelchPsdResult psd,
    required int sampleRate,
    required int fftSize,
    required int bandCount,
  }) {
    final binHz = sampleRate / fftSize;
    final halfBins = psd.meanBinPower.length;
    final meanBandSum = Float64List(bandCount);
    final meanBandCount = Int32List(bandCount);

    for (var k = 0; k < halfBins; k++) {
      final b = (k * binHz / _kBandStepHz).floor();
      if (b >= 0 && b < bandCount) {
        meanBandSum[b] += psd.meanBinPower[k];
        meanBandCount[b]++;
      }
    }

    final result = List<double>.filled(bandCount, -160.0);
    for (var b = 0; b < bandCount; b++) {
      final meanPower =
          meanBandCount[b] > 0 ? meanBandSum[b] / meanBandCount[b] : 0.0;
      final meanDb = _powerToDb(meanPower);

      final hist = psd.frameBandPowerHistory[b];
      if (hist.isEmpty) {
        result[b] = meanDb;
      } else {
        hist.sort();
        final p95Idx = ((hist.length - 1) * 0.95).round();
        final p95Db = _powerToDb(hist[p95Idx]);
        // Blend mean Welch PSD with 95th-percentile transient power so sparse
        // cymbals register while true brick-wall dead zones stay at floor.
        result[b] = math.max(meanDb, p95Db - 2.0);
      }
    }
    return result;
  }

  static _ShelfCandidate? _detectBrickWallShelf({
    required List<double> bandDb,
    required List<double> bandFreqs,
    required double refDb,
    required double nyquist,
    required int sampleRate,
  }) {
    final maxCandidateHz = math.min(
      nyquist - 1000.0,
      sampleRate >= 88200 ? 25000.0 : 20750.0,
    );
    if (maxCandidateHz < 14500.0) return null;

    final lowRefDb = _meanBandRange(bandDb, 10000.0, 12500.0);
    _ShelfCandidate? best;

    for (var fc = 14500.0; fc <= maxCandidateHz; fc += _kBandStepHz) {
      final belowDb = _meanBandRange(bandDb, fc - 1500.0, fc);
      // Skip a 500 Hz transition band [fc, fc + 500) to tolerate finite-order
      // codec low-pass skirts while still requiring a sharp cliff.
      final aboveStart = fc + 500.0;
      final aboveNearEnd = math.min(fc + 2500.0, nyquist - 250.0);
      final aboveAllEnd = math.min(fc + 6500.0, nyquist - 250.0);
      if (aboveNearEnd <= aboveStart) continue;

      final aboveNearDb = _meanBandRange(bandDb, aboveStart, aboveNearEnd);
      final aboveAllDb = _meanBandRange(bandDb, aboveStart, aboveAllEnd);
      final aboveMaxDb = _maxBandRange(
        bandDb,
        math.min(fc + 1000.0, aboveNearEnd - 1.0),
        aboveAllEnd,
      );

      // Must have real audible signal energy below the candidate cutoff.
      if (belowDb < -82.0 || belowDb < refDb - 26.0) continue;

      final dropNear = belowDb - aboveNearDb;
      final dropAll = belowDb - aboveAllDb;
      final dropMax = belowDb - aboveMaxDb;

      // Measure gradual slope leading up to fc to reject smooth acoustic roll-off.
      final spanKhz = math.max(1.0, (fc - 11250.0) / 1000.0);
      final preSlopeDbPerKhz = math.max(0.0, (lowRefDb - belowDb) / spanKhz);

      // Brick-wall criteria:
      // 1. Sharp local drop >= 20 dB over ~1.5 kHz transition
      // 2. Sustained dead plateau above fc (dropAll >= 22 dB, no recovery above fc)
      // 3. Clearly steeper than the preceding gradual spectral slope
      // 4. Above-cutoff region sits near quantization/noise floor or far below ref
      final isSharpCliff = dropNear >= 20.0 &&
          dropAll >= 22.0 &&
          dropMax >= 17.0 &&
          dropNear >= (preSlopeDbPerKhz * 2.5 + 14.0) &&
          (aboveAllDb <= -76.0 || aboveAllDb <= refDb - 28.0);

      if (!isSharpCliff) continue;

      // Refine cutoff to the exact 500 Hz band where energy crosses belowDb - 10 dB.
      var refinedFc = fc;
      final startBand = math.max(0, ((fc - 500.0) / _kBandStepHz).floor());
      final endBand = math.min(
        bandDb.length - 1,
        ((fc + 1000.0) / _kBandStepHz).floor(),
      );
      for (var b = startBand; b <= endBand; b++) {
        if (bandDb[b] <= belowDb - 10.0) {
          refinedFc = b * _kBandStepHz;
          break;
        }
      }

      final score = dropNear + 0.6 * dropAll;
      final conf = (0.62 + ((dropNear - 20.0) / 45.0) * 0.35).clamp(0.62, 0.98);

      // Prefer the clearest steep shelf (breaking ties toward lower cutoff).
      if (best == null || score > best.score + 3.0) {
        best = _ShelfCandidate(
          cutoffHz: refinedFc,
          dropDb: dropNear,
          score: score,
          confidence: conf,
        );
      }
    }

    return best;
  }

  static double _estimateEffectiveUpperReach(
    List<double> bandDb,
    List<double> bandFreqs,
    double refDb,
  ) {
    final floorThresh = math.max(-92.0, refDb - 36.0);
    for (var b = bandDb.length - 1; b >= 0; b--) {
      if (bandDb[b] >= floorThresh) {
        return bandFreqs[b] + _kBandStepHz * 0.5;
      }
    }
    return 0.0;
  }

  static double _meanBandRange(
    List<double> bandDb,
    double startHz,
    double endHz,
  ) {
    final startIdx = math.max(0, (startHz / _kBandStepHz).floor());
    final endIdx = math.min(bandDb.length, (endHz / _kBandStepHz).ceil());
    if (endIdx <= startIdx) return -160.0;
    var sum = 0.0;
    for (var i = startIdx; i < endIdx; i++) {
      sum += bandDb[i];
    }
    return sum / (endIdx - startIdx);
  }

  static double _maxBandRange(
    List<double> bandDb,
    double startHz,
    double endHz,
  ) {
    final startIdx = math.max(0, (startHz / _kBandStepHz).floor());
    final endIdx = math.min(bandDb.length, (endHz / _kBandStepHz).ceil());
    if (endIdx <= startIdx) return -160.0;
    var maxVal = -180.0;
    for (var i = startIdx; i < endIdx; i++) {
      if (bandDb[i] > maxVal) maxVal = bandDb[i];
    }
    return maxVal;
  }

  static _CompactUiBands _buildCompactUiBands(
    List<double> bandFreqs,
    List<double> bandDb,
    double nyquist,
  ) {
    final maxDisplayHz = math.min(nyquist, 48000.0);
    final stepHz = maxDisplayHz > 26000.0 ? 2000.0 : 1000.0;
    final freqs = <double>[];
    final energies = <double>[];

    for (var f = 1000.0; f < maxDisplayHz; f += stepHz) {
      final db = _meanBandRange(bandDb, f, math.min(f + stepHz, maxDisplayHz));
      freqs.add(f + stepHz * 0.5);
      energies.add(db.clamp(-140.0, 0.0));
    }
    return _CompactUiBands(frequenciesHz: freqs, energiesDb: energies);
  }

  static double _powerToDb(double power) {
    if (power <= _kMinPower || !power.isFinite) return -180.0;
    return 10.0 * math.log(power) / math.ln10;
  }

  /// Iterative in-place radix-2 Cooley-Tukey FFT.
  ///
  /// [real] and [imag] must share the same power-of-two length `N`.
  static void fftInPlace(Float64List real, Float64List imag) {
    final n = real.length;
    assert(n == imag.length && n > 0 && (n & (n - 1)) == 0);

    // Bit-reversal permutation
    var j = 0;
    for (var i = 1; i < n; i++) {
      var bit = n >> 1;
      while ((j & bit) != 0) {
        j ^= bit;
        bit >>= 1;
      }
      j ^= bit;
      if (i < j) {
        final tr = real[i];
        real[i] = real[j];
        real[j] = tr;
        final ti = imag[i];
        imag[i] = imag[j];
        imag[j] = ti;
      }
    }

    // Butterfly stages
    for (var len = 2; len <= n; len <<= 1) {
      final halfLen = len >> 1;
      final angle = -2.0 * math.pi / len;
      final wStepRe = math.cos(angle);
      final wStepIm = math.sin(angle);

      for (var i = 0; i < n; i += len) {
        var wRe = 1.0;
        var wIm = 0.0;
        for (var k = 0; k < halfLen; k++) {
          final evenIdx = i + k;
          final oddIdx = evenIdx + halfLen;

          final oddRe = real[oddIdx];
          final oddIm = imag[oddIdx];
          final tRe = oddRe * wRe - oddIm * wIm;
          final tIm = oddRe * wIm + oddIm * wRe;

          final evenRe = real[evenIdx];
          final evenIm = imag[evenIdx];
          real[evenIdx] = evenRe + tRe;
          imag[evenIdx] = evenIm + tIm;
          real[oddIdx] = evenRe - tRe;
          imag[oddIdx] = evenIm - tIm;

          final nextWRe = wRe * wStepRe - wIm * wStepIm;
          wIm = wRe * wStepIm + wIm * wStepRe;
          wRe = nextWRe;
        }
      }
    }
  }
}

class _WelchPsdResult {
  const _WelchPsdResult({
    required this.meanBinPower,
    required this.frameBandPowerHistory,
    required this.totalFrames,
  });

  final Float64List meanBinPower;
  final List<List<double>> frameBandPowerHistory;
  final int totalFrames;
}

class _ShelfCandidate {
  const _ShelfCandidate({
    required this.cutoffHz,
    required this.dropDb,
    required this.score,
    required this.confidence,
  });

  final double cutoffHz;
  final double dropDb;
  final double score;
  final double confidence;
}

class _CompactUiBands {
  const _CompactUiBands({
    required this.frequenciesHz,
    required this.energiesDb,
  });

  final List<double> frequenciesHz;
  final List<double> energiesDb;
}
