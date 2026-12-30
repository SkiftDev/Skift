import 'dart:convert';
import 'dart:math' as math;

import '../models/audio_fx_state.dart';

/// Skift EQ log-spaced Graphic EQ band layouts (5–32 bands) and linearly
/// interpolated constant-Q (`1.0841..3.33`) matching `native DSP engine` (`equ5`).
class GraphicEqLayouts {
  const GraphicEqLayouts._();

  static const List<double> freqs5 = <double>[
    60.0,
    234.557941,
    916.952248,
    3584.531309,
    14000.0,
  ];

  static const List<double> freqs10 = <double>[
    31.0,
    62.129717,
    124.519465,
    249.559929,
    500.163628,
    1002.419352,
    2009.031982,
    4026.469422,
    8069.784703,
    16000.0,
  ];

  static const List<double> freqs12 = <double>[
    29.5,
    52.277225,
    92.641042,
    164.170147,
    290.927512,
    515.555430,
    913.620778,
    1619.036136,
    2869.109551,
    5084.377434,
    9010.074667,
    16000.0,
  ];

  static const List<double> freqs15 = <double>[
    25.0,
    39.685026,
    62.996052,
    100.0,
    158.740105,
    251.984210,
    400.0,
    634.960421,
    1007.936840,
    1600.0,
    2539.841683,
    4031.747360,
    6400.0,
    10159.366733,
    16000.0,
  ];

  static const List<double> freqs31 = <double>[
    16.0,
    20.0,
    26.0,
    32.0,
    41.0,
    52.0,
    66.0,
    84.0,
    107.0,
    135.0,
    171.0,
    218.0,
    276.0,
    350.0,
    444.0,
    563.0,
    715.0,
    907.0,
    1151.0,
    1460.0,
    1852.0,
    2349.0,
    2980.0,
    3781.0,
    4797.0,
    6086.0,
    7721.0,
    9795.0,
    12426.0,
    15765.0,
    20000.0,
  ];

  static const List<int> supportedCounts = <int>[5, 10, 12, 15, 24, 31];

  static bool validCount(int count) => count >= 5 && count <= 32;

  static List<double> _logSpaced(int count, double startHz, double endHz) {
    if (count <= 1) return <double>[startHz.roundToDouble()];
    final logStart = math.log(startHz) / math.ln10;
    final logEnd = math.log(endHz) / math.ln10;
    return List<double>.generate(
      count,
      (i) => math
          .pow(10.0, logStart + (logEnd - logStart) * (i / (count - 1)))
          .toDouble()
          .roundToDouble(),
      growable: false,
    );
  }

  /// Exact Skift EQ `Lׅ/qi;.А` Graphic EQ frequency spans (integer-rounded Hz).
  static List<double> freqsForCount(int count) {
    if (!validCount(count)) return _logSpaced(10, 31.0, 16000.0);
    if (count < 10) return _logSpaced(count, 60.0, 14000.0);
    if (count < 12) return _logSpaced(count, 31.0, 16000.0);
    if (count < 15) return _logSpaced(count, 29.5, 16000.0);
    if (count < 24) return _logSpaced(count, 25.0, 16000.0);
    if (count < 31) return _logSpaced(count, 25.0, 20000.0);
    return _logSpaced(count, 15.87401, 20000.0);
  }

  /// Skift EQ exact graphic EQ Q interpolation (`1.084095..3.33` across `5..32` bands).
  static double qForCount(int count) {
    final n = count.clamp(5, 32);
    return 1.084095 + (3.33 - 1.084095) * ((n - 5) / 27.0);
  }

  static String formatFreqLabel(double hz) {
    if (hz >= 1000.0) {
      final khz = hz / 1000.0;
      if ((khz - khz.roundToDouble()).abs() < 0.05) {
        return '${khz.round()}k';
      }
      return '${khz.toStringAsFixed(1)}k';
    }
    if ((hz - hz.roundToDouble()).abs() >= 0.2) {
      return hz.toStringAsFixed(1);
    }
    return '${hz.round()}';
  }

  /// Log-frequency linear interpolation to cleanly resample a graphic EQ curve
  /// when switching between 5, 10, 15, and 31 bands without losing curve shape.
  static List<double> resampleCurve({
    required List<double> sourceFreqs,
    required List<double> sourceGains,
    required List<double> targetFreqs,
  }) {
    if (sourceFreqs.isEmpty || sourceGains.isEmpty) {
      return List<double>.filled(targetFreqs.length, 0.0);
    }
    final n = math.min(sourceFreqs.length, sourceGains.length);
    final srcLog = List<double>.generate(
      n,
      (i) => math.log(sourceFreqs[i].clamp(10.0, 22000.0)),
    );
    return List<double>.generate(targetFreqs.length, (tIdx) {
      final tf = math.log(targetFreqs[tIdx].clamp(10.0, 22000.0));
      if (tf <= srcLog.first) return sourceGains.first.clamp(-15.0, 15.0);
      if (tf >= srcLog.last) return sourceGains[n - 1].clamp(-15.0, 15.0);
      for (var i = 0; i < n - 1; i++) {
        if (tf >= srcLog[i] && tf <= srcLog[i + 1]) {
          final span = srcLog[i + 1] - srcLog[i];
          final frac = span > 1e-9 ? (tf - srcLog[i]) / span : 0.0;
          final g =
              sourceGains[i] + (sourceGains[i + 1] - sourceGains[i]) * frac;
          return (g * 10.0).round() / 10.0;
        }
      }
      return 0.0;
    });
  }
}

/// Normalized 64-bit biquad filter coefficients `(b0, b1, b2, a1, a2)`.
class BiquadCoeffs {
  const BiquadCoeffs(this.b0, this.b1, this.b2, this.a1, this.a2);

  static const BiquadCoeffs identity = BiquadCoeffs(1.0, 0.0, 0.0, 0.0, 0.0);

  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;

  /// Evaluates exact complex transfer function `H(e^{jw})` at [freqHz].
  ({double re, double im}) evalComplex(double freqHz, double sampleRate) {
    final f = freqHz.clamp(0.0, sampleRate * 0.5 - 1.0);
    final w = 2.0 * math.pi * f / sampleRate;
    final cosW = math.cos(w);
    final sinW = math.sin(w);
    final cos2W = cosW * cosW - sinW * sinW;
    final sin2W = 2.0 * sinW * cosW;

    final numRe = b0 + b1 * cosW + b2 * cos2W;
    final numIm = -(b1 * sinW + b2 * sin2W);
    final denRe = 1.0 + a1 * cosW + a2 * cos2W;
    final denIm = -(a1 * sinW + a2 * sin2W);
    final denSq = (denRe * denRe + denIm * denIm).clamp(1e-24, double.infinity);

    return (
      re: (numRe * denRe + numIm * denIm) / denSq,
      im: (numIm * denRe - numRe * denIm) / denSq,
    );
  }

  /// Exact digital magnitude response (in dB) at [freqHz] for [sampleRate].
  double magnitudeDbAt(double freqHz, double sampleRate) {
    final h = evalComplex(freqHz, sampleRate);
    final magSq = (h.re * h.re + h.im * h.im).clamp(1e-12, 1e12);
    return 10.0 * (math.log(magSq) / math.ln10);
  }
}

/// Exact Skift EQ `build-1039` (`equ5`) 64-bit TDF-II transfer function math:
/// - **Stage 1**: Parallel symmetric LP Bass (`90 Hz, Q 0.8`) & HP Treble (`10 kHz, Q 0.6`),
///   scaled by `k = exp2(dB * 0.16609640474436813) - 1` and summed with dry input.
/// - **Stage 2**: Parallel anti-symmetric BP Graphic EQ (`5–32` log-spaced bands,
///   `Q = 1.0841..3.33`), summed into the same parallel accumulator.
/// - **Stage 3**: Cascaded series RBJ/APO Parametric EQ (`PK`, `LS`, `HS`, `BP_APO`,
///   `LP`, `HP`, `BP`, `Notch`) and AutoEQ.
/// - **Dynamic Headroom & Border Gain (`dsp_border_gain`)**:
///   `vol_mb = preamp_mb + effective_no_dvc_headroom_mb + master_mb`,
///   tapering Bass (`22.5 -> 15.0 dB` above `-8 dB`) and Treble/EQ (`15.0 -> 12.5 dB` above `-3 dB`).
class EqResponseMath {
  const EqResponseMath._();

  static const double defaultSampleRate = 48000.0;
  static const double _dbToLog2 = 0.16609640474436813; // 1 / (20 * log10(2))

  /// Skift EQ `k = 10^(gainDb/20) - 1` via `exp2(gainDb * 0.16609640474436813) - 1`.
  static double parallelScaleK(double gainDb) =>
      math.pow(2.0, gainDb * _dbToLog2).toDouble() - 1.0;

  /// Scales a unit-gain parallel base prototype by `k = 10^(gainDb/20) - 1`.
  static BiquadCoeffs scaleParallel(BiquadCoeffs base, double gainDb) {
    final k = parallelScaleK(gainDb);
    return BiquadCoeffs(
      base.b0 * k,
      base.b1 * k,
      base.b2 * k,
      base.a1,
      base.a2,
    );
  }

  /// Skift EQ `vol_mb = preamp_mb + effective_no_dvc_headroom_mb + master_mb`.
  static double volMb(AudioFxState fx, {double masterVolumeDb = 0.0}) {
    final preampMb = fx.preampDb.clamp(-24.0, 24.0) * 100.0;
    final noDvcDb = fx.lab.dvcEnabled
        ? 0.0
        : fx.lab.noDvcHeadroomDb.clamp(-24.0, 0.0);
    final masterMb = masterVolumeDb.clamp(-200.0, 10.0) * 100.0;
    return preampMb + noDvcDb * 100.0 + masterMb;
  }

  /// Skift EQ `dsp_border_gain` Bass max dB (`22.5 dB` <= -8 dB, tapers to `15.0 dB` at 0 dB).
  static double bassMaxDb(AudioFxState fx, {double masterVolumeDb = 0.0}) {
    final v = volMb(fx, masterVolumeDb: masterVolumeDb);
    if (!fx.lab.dspBorderGain || v <= -800.0) return 22.5;
    return math.max(0.0, 15.0 - 0.0075 * v);
  }

  /// Skift EQ `dsp_border_gain` Treble & EQ max dB (`15.0 dB` <= -3 dB, tapers to `12.5 dB` at 0 dB).
  static double bandMaxDb(AudioFxState fx, {double masterVolumeDb = 0.0}) {
    final v = volMb(fx, masterVolumeDb: masterVolumeDb);
    if (!fx.lab.dspBorderGain || v <= -300.0) return 15.0;
    return math.max(0.0, 12.5 - (1.0 / 120.0) * v);
  }

  /// Exact `equ5_calc_coefs_w_gain` biquad prototype for all filter types.
  static BiquadCoeffs computeBiquadCoeffs({
    required ParametricFilterType type,
    required double centerFreqHz,
    required double gainDb,
    required double q,
    double sampleRate = defaultSampleRate,
  }) {
    final sr = sampleRate.clamp(8000.0, 192000.0);
    final fc = centerFreqHz.clamp(0.0, sr * 0.5 - 1.0);
    final safeQ = q.clamp(0.1, 30.0);
    final w0 = 2.0 * math.pi * fc / sr;
    final cosW0 = math.cos(w0);
    final sinW0 = math.sin(w0);
    final alpha = sinW0 / (2.0 * safeQ);

    switch (type) {
      case ParametricFilterType.lowPass:
        final invA0 = 1.0 / (1.0 + alpha);
        final b0 = (1.0 - cosW0) * 0.5 * invA0;
        return BiquadCoeffs(
          b0,
          (1.0 - cosW0) * invA0,
          b0,
          (-2.0 * cosW0) * invA0,
          (1.0 - alpha) * invA0,
        );
      case ParametricFilterType.highPass:
        final invA0 = 1.0 / (1.0 + alpha);
        final b0 = (1.0 + cosW0) * 0.5 * invA0;
        return BiquadCoeffs(
          b0,
          -(1.0 + cosW0) * invA0,
          b0,
          (-2.0 * cosW0) * invA0,
          (1.0 - alpha) * invA0,
        );
      case ParametricFilterType.bandPass:
        final invA0 = 1.0 / (1.0 + alpha);
        final b0 = alpha * invA0;
        return BiquadCoeffs(
          b0,
          0.0,
          -b0,
          (-2.0 * cosW0) * invA0,
          (1.0 - alpha) * invA0,
        );
      case ParametricFilterType.peaking:
        if (gainDb.abs() < 1e-6) return BiquadCoeffs.identity;
        final a = math.pow(10.0, gainDb / 40.0).toDouble();
        final invA0 = 1.0 / (1.0 + alpha / a);
        return BiquadCoeffs(
          (1.0 + alpha * a) * invA0,
          (-2.0 * cosW0) * invA0,
          (1.0 - alpha * a) * invA0,
          (-2.0 * cosW0) * invA0,
          (1.0 - alpha / a) * invA0,
        );
      case ParametricFilterType.lowShelf:
        if (gainDb.abs() < 1e-6) return BiquadCoeffs.identity;
        final a = math.pow(10.0, gainDb / 40.0).toDouble();
        final twoSqrtAAlpha = 2.0 * math.sqrt(a) * alpha;
        final invA0 = 1.0 / ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha);
        return BiquadCoeffs(
          a * ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha) * invA0,
          2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0) * invA0,
          a * ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0,
          -2.0 * ((a - 1.0) + (a + 1.0) * cosW0) * invA0,
          ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0,
        );
      case ParametricFilterType.highShelf:
        if (gainDb.abs() < 1e-6) return BiquadCoeffs.identity;
        final a = math.pow(10.0, gainDb / 40.0).toDouble();
        final twoSqrtAAlpha = 2.0 * math.sqrt(a) * alpha;
        final invA0 = 1.0 / ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha);
        return BiquadCoeffs(
          a * ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha) * invA0,
          -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW0) * invA0,
          a * ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0,
          2.0 * ((a - 1.0) - (a + 1.0) * cosW0) * invA0,
          ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha) * invA0,
        );
      case ParametricFilterType.bandPassApo:
        final invA0 = 1.0 / (1.0 + alpha);
        final aLin = math.pow(10.0, gainDb / 20.0).toDouble();
        final b0 = alpha * aLin * invA0;
        return BiquadCoeffs(
          b0,
          0.0,
          -b0,
          (-2.0 * cosW0) * invA0,
          (1.0 - alpha) * invA0,
        );
      case ParametricFilterType.notch:
        final invA0 = 1.0 / (1.0 + alpha);
        final a1 = (-2.0 * cosW0) * invA0;
        return BiquadCoeffs(invA0, a1, invA0, a1, (1.0 - alpha) * invA0);
    }
  }

  /// Evaluates a single biquad filter's magnitude response in dB at [evalFreqHz].
  static double filterMagnitudeDb({
    required ParametricFilterType type,
    required double centerFreqHz,
    required double gainDb,
    required double q,
    required double evalFreqHz,
    double sampleRate = defaultSampleRate,
  }) {
    final sr = sampleRate.clamp(8000.0, 192000.0);
    final coeffs = computeBiquadCoeffs(
      type: type,
      centerFreqHz: centerFreqHz,
      gainDb: gainDb,
      q: q,
      sampleRate: sr,
    );
    return coeffs.magnitudeDbAt(evalFreqHz, sr);
  }

  /// Evaluates the exact Skift EQ `equ5` 3-stage transfer function (dB) of [fx]:
  /// `H(z) = (1 + sum(Stage1 parallel LP/HP) + sum(Stage2 parallel BP)) * prod(Stage3 cascade)`.
  static List<double> evaluateResponseCurve(
    AudioFxState fx, {
    required List<double> freqsHz,
    EqChannel channel = EqChannel.stereo,
    bool includeTone = false,
    bool includeAutoEq = false,
    double sampleRate = defaultSampleRate,
    double masterVolumeDb = 0.0,
  }) {
    final count = freqsHz.length;
    if (count == 0) return const <double>[];
    final sr = sampleRate.clamp(8000.0, 192000.0);
    final maxBass = bassMaxDb(fx, masterVolumeDb: masterVolumeDb);
    final maxBand = bandMaxDb(fx, masterVolumeDb: masterVolumeDb);

    final parallelFilters = <BiquadCoeffs>[];
    final cascadeFilters = <BiquadCoeffs>[];

    // Stage 1: Parallel LP Bass & HP Treble (Skift EQ Band.y: 0..15 dB -> [0..1])
    if (includeTone && fx.toneEnabled) {
      final bassNorm = (fx.bassGainDb / 15.0).clamp(0.0, 1.0);
      final bassDb = bassNorm * maxBass;
      if (bassDb > 1e-4) {
        final lp = computeBiquadCoeffs(
          type: ParametricFilterType.lowPass,
          centerFreqHz: fx.bassFreqHz.clamp(20.0, 250.0),
          gainDb: 0.0,
          q: fx.bassQ.clamp(0.1, 2.0),
          sampleRate: sr,
        );
        parallelFilters.add(scaleParallel(lp, bassDb));
      }
      final trebleNorm = (fx.trebleGainDb / 15.0).clamp(0.0, 1.0);
      final trebleDb = trebleNorm * maxBand;
      if (trebleDb > 1e-4) {
        final hp = computeBiquadCoeffs(
          type: ParametricFilterType.highPass,
          centerFreqHz: fx.trebleFreqHz.clamp(5000.0, 15000.0),
          gainDb: 0.0,
          q: fx.trebleQ.clamp(0.1, 2.0),
          sampleRate: sr,
        );
        parallelFilters.add(scaleParallel(hp, trebleDb));
      }
    }

    // Stage 2 (Graphic Parallel BP) or Stage 3 (Parametric Cascade)
    if (fx.eqEnabled) {
      if (fx.eqMode == EqMode.graphic) {
        final gFreqs = fx.graphicCenters;
        final gGains = fx.activeGraphicGains;
        final q = GraphicEqLayouts.qForCount(fx.graphicBandCount);
        final n = math.min(gFreqs.length, gGains.length);
        for (var i = 0; i < n; i++) {
          final norm = (gGains[i] / 15.0).clamp(-1.0, 1.0);
          final db = norm * maxBand;
          if (db.abs() < 1e-4) continue;
          final bp = computeBiquadCoeffs(
            type: ParametricFilterType.bandPass,
            centerFreqHz: gFreqs[i],
            gainDb: 0.0,
            q: q,
            sampleRate: sr,
          );
          parallelFilters.add(scaleParallel(bp, db));
        }
      } else {
        for (final band in fx.parametricBands) {
          if (!band.enabled) continue;
          if (channel == EqChannel.left && band.channel == EqChannel.right) {
            continue;
          }
          if (channel == EqChannel.right && band.channel == EqChannel.left) {
            continue;
          }
          final effectiveGain = band.gainDb.abs() > 15.0
              ? band.gainDb.clamp(-36.0, 36.0)
              : (band.gainDb / 15.0).clamp(-1.0, 1.0) * maxBand;
          final c = computeBiquadCoeffs(
            type: band.type,
            centerFreqHz: band.freqHz,
            gainDb: effectiveGain,
            q: band.q.clamp(0.1, 12.0),
            sampleRate: sr,
          );
          if (!identical(c, BiquadCoeffs.identity)) {
            cascadeFilters.add(c);
          }
        }
      }
    }

    // Stage 3 (AutoEQ cascaded filters or 10-band fallback)
    if (includeAutoEq && fx.activeAutoEq != null) {
      final auto = fx.activeAutoEq!;
      if (auto.filters.isNotEmpty) {
        for (final f in auto.filters) {
          if (!f.enabled ||
              (channel != EqChannel.stereo &&
                  f.channel != EqChannel.stereo &&
                  channel != f.channel)) {
            continue;
          }
          final ft = ParametricFilterType.fromAutoEqCode(f.type);
          final c = computeBiquadCoeffs(
            type: ft,
            centerFreqHz: f.freq,
            gainDb: f.gain.clamp(-36.0, 36.0),
            q: f.q.clamp(0.1, 30.0),
            sampleRate: sr,
          );
          if (!identical(c, BiquadCoeffs.identity)) {
            cascadeFilters.add(c);
          }
        }
      } else {
        final q10 = GraphicEqLayouts.qForCount(10);
        final freqs10 = GraphicEqLayouts.freqsForCount(10);
        final n = math.min(freqs10.length, auto.bands.length);
        for (var b = 0; b < n; b++) {
          if (auto.bands[b].abs() < 1e-4) continue;
          cascadeFilters.add(
            computeBiquadCoeffs(
              type: ParametricFilterType.peaking,
              centerFreqHz: freqs10[b],
              gainDb: auto.bands[b],
              q: q10,
              sampleRate: sr,
            ),
          );
        }
      }
    }

    final result = List<double>.filled(count, 0.0);
    for (var i = 0; i < count; i++) {
      final hz = freqsHz[i];
      var re = 1.0;
      var im = 0.0;
      for (final p in parallelFilters) {
        final h = p.evalComplex(hz, sr);
        re += h.re;
        im += h.im;
      }
      for (final c in cascadeFilters) {
        final h = c.evalComplex(hz, sr);
        final nr = re * h.re - im * h.im;
        final ni = re * h.im + im * h.re;
        re = nr;
        im = ni;
      }
      final magSq = (re * re + im * im).clamp(1e-12, 1e12);
      result[i] = 10.0 * (math.log(magSq) / math.ln10);
    }
    return result;
  }

  /// Generates [pointCount] logarithmically spaced frequencies from 20 Hz to 20 kHz.
  static List<double> logFrequencyGrid(int pointCount) {
    final count = pointCount.clamp(8, 256);
    const minLog = 1.3010299956639813; // log10(20)
    const maxLog = 4.301029995663981; // log10(20000)
    return List<double>.generate(count, (i) {
      final frac = count > 1 ? i / (count - 1) : 0.0;
      return math.pow(10.0, minLog + (maxLog - minLog) * frac).toDouble();
    });
  }

  /// Builds a high-resolution frequency grid that guarantees every active
  /// parametric and AutoEQ center frequency (plus half-gain shoulders) is sampled
  /// directly so narrow Q=12–18 peaks are never clipped between coarse log bins.
  static List<double> peakAwareFrequencyGrid(
    AudioFxState fx, {
    int basePoints = 128,
  }) {
    final freqs = logFrequencyGrid(basePoints).toList(growable: true);

    void addPeakWithShoulders(double fc, double q) {
      final c = fc.clamp(20.0, 20000.0);
      freqs.add(c);
      final safeQ = q.clamp(0.3, 18.0);
      final halfBw = 0.5 / safeQ;
      final s = math.sqrt(halfBw * halfBw + 1.0);
      final fLo = (c * (-halfBw + s)).clamp(20.0, 20000.0);
      final fHi = (c * (halfBw + s)).clamp(20.0, 20000.0);
      freqs.add(fLo);
      freqs.add(fHi);
    }

    if (fx.eqEnabled && fx.eqMode == EqMode.parametric) {
      for (final b in fx.parametricBands) {
        if (b.enabled && b.gainDb.abs() >= 0.05) {
          addPeakWithShoulders(b.freqHz, b.q);
        }
      }
    }
    final auto = fx.activeAutoEq;
    if (auto != null && auto.filters.isNotEmpty) {
      for (final f in auto.filters) {
        if (f.gain.abs() >= 0.05) {
          addPeakWithShoulders(f.freq, f.q);
        }
      }
    }

    freqs.sort();
    // Deduplicate near-identical frequencies (< 0.15% spacing) to keep curve strictly monotonic
    final dedup = <double>[];
    for (final f in freqs) {
      if (dedup.isEmpty || f > dedup.last * 1.0015) {
        dedup.add(f);
      }
    }
    return dedup;
  }

  /// Computes the exact peak positive boost (in dB) across both L and R channels
  /// including stacked User EQ + Tone + AutoEQ (accounting for AutoEQ's own
  /// native preamp without double-attenuating), so Auto-Preamp prevents digital
  /// clipping with 0.0 dB headroom error.
  static double computeAutoPreampDb(AudioFxState fx) {
    final grid = peakAwareFrequencyGrid(fx, basePoints: 128);
    final curveL = evaluateResponseCurve(
      fx,
      freqsHz: grid,
      channel: EqChannel.left,
      includeTone: true,
      includeAutoEq: true,
    );
    final curveR = fx.hasChannelSplitEq
        ? evaluateResponseCurve(
            fx,
            freqsHz: grid,
            channel: EqChannel.right,
            includeTone: true,
            includeAutoEq: true,
          )
        : curveL;
    // SkiftDspCore already applies `auto.preamp` when parametric AutoEQ filters exist
    final auto = fx.activeAutoEq;
    final autoAppliedPreamp = auto?.preamp.clamp(-24.0, 12.0) ?? 0.0;
    var maxPeak = 0.0;
    for (var i = 0; i < grid.length; i++) {
      final pL = curveL[i] + autoAppliedPreamp;
      final pR = curveR[i] + autoAppliedPreamp;
      if (pL > maxPeak) maxPeak = pL;
      if (pR > maxPeak) maxPeak = pR;
    }
    if (maxPeak <= 0.05) return 0.0;
    final neg = -maxPeak.clamp(0.0, 15.0);
    return (neg * 10.0).round() / 10.0;
  }

  /// Projects any active EQ configuration (Graphic 5/10/15/31, Parametric, Tone,
  /// AutoEQ) onto Android `DynamicsProcessing`'s 31 ISO bands so external apps
  /// (Spotify, YouTube, TikTok, etc.) hear the exact same frequency contour!
  static List<double> projectTo31BandGains(AudioFxState fx) {
    final curve = evaluateResponseCurve(
      fx,
      freqsHz: GraphicEqLayouts.freqs31,
      channel: EqChannel.stereo,
      includeTone: true,
      includeAutoEq: true,
    );
    return curve.map((db) => db.clamp(-15.0, 15.0)).toList(growable: false);
  }

  /// Projects [fx] onto a peak-aware dense frequency curve (20 Hz..20 kHz)
  /// capturing every narrow Q=12–18 parametric/AutoEQ peak directly for
  /// peak-adaptive cutoff allocation inside Android `DynamicsProcessing`.
  static ({List<double> freqsHz, List<double> gainsL, List<double> gainsR})
      projectToHighResCurves(
    AudioFxState fx, {
    int pointCount = 96,
  }) {
    final freqs = peakAwareFrequencyGrid(fx, basePoints: pointCount);
    final rawL = evaluateResponseCurve(
      fx,
      freqsHz: freqs,
      channel: EqChannel.left,
      includeTone: true,
      includeAutoEq: true,
    );
    final rawR = fx.hasChannelSplitEq
        ? evaluateResponseCurve(
            fx,
            freqsHz: freqs,
            channel: EqChannel.right,
            includeTone: true,
            includeAutoEq: true,
          )
        : rawL;
    return (
      freqsHz: freqs,
      gainsL: rawL.map((db) => db.clamp(-15.0, 15.0)).toList(growable: false),
      gainsR: rawR.map((db) => db.clamp(-15.0, 15.0)).toList(growable: false),
    );
  }
}

/// Full portable backup of Skift's entire Equalizer configuration:
/// active EQ/Tone/Bass/Treble/Preamp/Limiter/Lab/AutoEQ/Stereo state,
/// all saved user presets, and all per-device/song auto-assignments.
class SkiftEqualizerBackup {
  const SkiftEqualizerBackup({
    required this.version,
    required this.current,
    required this.savedPresets,
    required this.deviceAssignments,
    this.globalAssignment,
    this.exportedAtIso,
  });

  static const String formatId = 'skift_eq_settings';
  static const int currentVersion = 1;

  final int version;
  final CustomFxPreset current;
  final List<CustomFxPreset> savedPresets;
  final Map<String, DeviceEqAssignment> deviceAssignments;
  final DeviceEqAssignment? globalAssignment;
  final String? exportedAtIso;
}

/// Parsed EQ preset imported from Skift Sound Lab `.json` or EqualizerAPO `.txt`.
class ImportedEqPreset {
  const ImportedEqPreset({
    required this.name,
    required this.eqMode,
    required this.preampDb,
    this.graphicBandCount = 10,
    this.graphicBands = const <double>[],
    this.parametricBands = const <ParametricEqBand>[],
    this.bassGainDb,
    this.bassFreqHz,
    this.bassQ,
    this.trebleGainDb,
    this.trebleFreqHz,
    this.trebleQ,
    this.eqEnabled,
    this.toneEnabled,
    this.autoPreamp,
    this.limiterEnabled,
    this.limiterThresholdDb,
    this.lab,
    this.autoEqEnabled,
    this.autoEq,
    this.stereoPan,
    this.stereoWidth,
    this.monoDownmix,
    this.swapChannels,
    this.monoMode,
    this.monoBassHz,
    this.stereoExpander,
    this.centerFocusDb,
    this.crossfeedLevel,
    this.crossfeedPreset,
    this.autoIspHeadroom,
    this.filterType,
    this.filterCutoffNorm,
    this.filterResonanceQ,
    this.originalJson,
    this.originalApo,
    this.singleObject = false,
  });

  final String name;
  final EqMode eqMode;
  final double preampDb;
  final int graphicBandCount;
  final List<double> graphicBands;
  final List<ParametricEqBand> parametricBands;
  final double? bassGainDb;
  final double? bassFreqHz;
  final double? bassQ;
  final double? trebleGainDb;
  final double? trebleFreqHz;
  final double? trebleQ;
  final bool? eqEnabled;
  final bool? toneEnabled;
  final bool? autoPreamp;
  final bool? limiterEnabled;
  final double? limiterThresholdDb;
  final SoundLabOptions? lab;
  final bool? autoEqEnabled;
  final AutoEqEntry? autoEq;
  final double? stereoPan;
  final double? stereoWidth;
  final bool? monoDownmix;
  final bool? swapChannels;
  final MonoMixMode? monoMode;
  final double? monoBassHz;
  final double? stereoExpander;
  final double? centerFocusDb;
  final double? crossfeedLevel;
  final String? crossfeedPreset;
  final bool? autoIspHeadroom;
  final SweepFilterType? filterType;
  final double? filterCutoffNorm;
  final double? filterResonanceQ;
  final Map<String, dynamic>? originalJson;
  final String? originalApo;
  final bool singleObject;

  String? get source =>
      originalApo ??
      (originalJson == null
          ? null
          : jsonEncode(singleObject ? originalJson : [originalJson]));

  bool matches(AudioFxState fx) {
    if ((autoPreamp != null ? fx.autoPreamp != autoPreamp : fx.autoPreamp) ||
        fx.preampDb != preampDb ||
        (eqEnabled != null && fx.eqEnabled != eqEnabled) ||
        (toneEnabled != null && fx.toneEnabled != toneEnabled) ||
        (limiterEnabled != null && fx.limiterEnabled != limiterEnabled) ||
        (limiterThresholdDb != null &&
            fx.limiterThresholdDb != limiterThresholdDb) ||
        (lab != null && jsonEncode(fx.lab.toJson()) != jsonEncode(lab!.toJson())) ||
        (bassGainDb != null &&
            (fx.bassGainDb != bassGainDb ||
                fx.bassQ != bassQ ||
                fx.bassFreqHz != bassFreqHz)) ||
        (trebleGainDb != null &&
            (fx.trebleGainDb != trebleGainDb ||
                fx.trebleQ != trebleQ ||
                fx.trebleFreqHz != trebleFreqHz))) {
      return false;
    }
    if (requiresParametricRouting) {
      return fx.eqMode == EqMode.parametric &&
          jsonEncode(fx.parametricBands) == jsonEncode(parametricBands);
    }
    return fx.eqMode == EqMode.graphic &&
        fx.graphicBandCount == graphicBandCount &&
        jsonEncode(fx.activeGraphicGains) == jsonEncode(graphicBands);
  }

  bool get requiresParametricRouting =>
      eqMode == EqMode.parametric ||
      parametricBands.any(
        (b) =>
            !b.enabled ||
            b.channel != EqChannel.stereo ||
            b.type != ParametricFilterType.peaking ||
            b.gainDb.abs() > 15,
      );
}

/// Full bidirectional codec for **Skift Sound Lab `.json`** presets and
/// **EqualizerAPO / AutoEQ `ParametricEQ.txt`** files.
///
/// Users can import their existing Skift Sound Lab presets directly into
/// Skift (file or clipboard) and export Skift presets in official Skift EQ
/// JSON or EqualizerAPO `.txt` format.
class SkiftEqCodec {
  const SkiftEqCodec._();

  static String _num(double n) =>
      n.toString().replaceFirst(RegExp(r'\.0$'), '');

  static List<ParametricEqBand> _graphic(AudioFxState fx) {
    final freqs = GraphicEqLayouts.freqsForCount(fx.graphicBandCount);
    final gains = fx.activeGraphicGains;
    return [
      for (var i = 0; i < freqs.length; i++)
        ParametricEqBand(
          id: 'g$i',
          freqHz: freqs[i],
          gainDb: gains[i],
          q: GraphicEqLayouts.qForCount(freqs.length),
        ),
    ];
  }

  static ImportedEqPreset? _unchanged(AudioFxState fx) {
    final source = fx.presetSource;
    if (source == null) return null;
    final parsed = parseAny(source);
    return parsed.length == 1 && parsed.first.matches(fx) ? parsed.first : null;
  }

  static String exportEqualizerApoTxt(
    AudioFxState fx, {
    required String presetName,
  }) {
    final original = _unchanged(fx);
    if (original?.originalApo != null && original!.name == presetName) {
      return original.originalApo!;
    }
    final out = StringBuffer()
      ..writeln('# ${presetName.replaceAll(RegExp(r'[\r\n]'), ' ')}')
      ..writeln('Preamp: ${fx.effectivePreampDb} dB');
    final bands =
        fx.eqMode == EqMode.parametric ? fx.parametricBands : _graphic(fx);
    EqChannel? current;
    var i = 0;
    for (final b in bands) {
      if (current != b.channel) {
        current = b.channel;
        out.writeln(
          'Channel: ${current == EqChannel.stereo ? 'all' : current.shortLabel}',
        );
      }
      out.write(
        'Filter ${++i}: ${b.enabled ? 'ON' : 'OFF'} ${b.type.apoCode} Fc ${_num(b.freqHz)} Hz',
      );
      if (b.type.usesGain) out.write(' Gain ${b.gainDb} dB');
      out.write(' Q ${b.q}');
      if (b.channel != EqChannel.stereo) {
        out.write(' # Channel=${b.channel.shortLabel}');
      }
      out.writeln();
    }
    if (current != null && current != EqChannel.stereo) {
      out.writeln('Channel: all');
    }
    return out.toString();
  }

  static const _number = r'([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[Ee][+-]?\d+)?)';
  static final _filter = RegExp(
    r'^Filter\s*\d*\s*:\s*(ON|OFF)\s+(PK|LSC?|HSC?|LSQ|HSQ|LPQ?|HPQ?|BP|NO)'
    r'(?:\s+'
    '$_number'
    r'\s*dB)?\s+Fc\s+'
    '$_number'
    r'\s*Hz'
    r'(?:\s+Gain\s+'
    '$_number'
    r'\s*dB)?(?:\s+Q\s+'
    '$_number'
    r')?\s*$',
    caseSensitive: false,
  );
  static final _preamp =
      RegExp(r'^Preamp\s*:\s*' '$_number' r'\s*dB$', caseSensitive: false);
  static final _channel =
      RegExp(r'^Channel\s*:\s*(L|R|all|L\s+R)$', caseSensitive: false);
  static final _hint = RegExp(r'^Channel\s*=\s*(L|R)$', caseSensitive: false);
  static bool _in(double v, double lo, double hi) =>
      v.isFinite && v >= lo && v <= hi;

  static ImportedEqPreset? parseEqualizerApoTxt(
    String rawText, {
    String fallbackName = 'APO Preset',
  }) {
    final bands = <ParametricEqBand>[];
    var channel = EqChannel.stereo;
    var explicitChannel = false;
    String? name;
    double? preamp;
    for (final original in const LineSplitter().convert(rawText.trim())) {
      final parts = original.split('#');
      final line = parts.first
          .trim()
          .replaceAll(RegExp(r'(?<=\d),(?=\d{3}(?:\D|$))'), '');
      final comment = parts.length > 1 ? parts[1].trim() : '';
      if (line.isEmpty) {
        if (comment.isNotEmpty && bands.isEmpty && preamp == null) {
          name ??= comment;
        }
        continue;
      }
      final pm = _preamp.firstMatch(line);
      if (pm != null) {
        preamp = (preamp ?? 0) + double.parse(pm[1]!);
        if (!_in(preamp, -24, 24)) return null;
        continue;
      }
      final cm = _channel.firstMatch(line);
      if (cm != null) {
        channel = EqChannel.fromId(cm[1]);
        explicitChannel = true;
        continue;
      }
      final m = _filter.firstMatch(line);
      if (m == null || bands.length == 64) return null;
      final code =
          m[2]!.toUpperCase().replaceAll('LSQ', 'LSC').replaceAll('HSQ', 'HSC');
      final type = ParametricFilterType.fromAutoEqCode(code);
      final slope = double.tryParse(m[3] ?? '');
      var hz = double.parse(m[4]!);
      final gain = double.tryParse(m[5] ?? '');
      final explicitQ = double.tryParse(m[6] ?? '');
      if (type.usesGain && gain == null ||
          !_in(gain ?? 0, -36, 36) ||
          explicitQ != null && !_in(explicitQ, 0.1, 30) ||
          (code == 'PK' || code == 'LPQ' || code == 'HPQ') &&
              explicitQ == null) {
        return null;
      }
      var q = explicitQ ?? (code == 'NO' ? 30.0 : math.sqrt(0.5));
      if (type == ParametricFilterType.lowShelf ||
          type == ParametricFilterType.highShelf) {
        // Equalizer APO distinguishes the corner (LS/HS with slope or Q)
        // from the center (LSC/HSC). Canonical bands always store centers.
        if (slope != null && (slope <= 0 || explicitQ != null)) return null;
        final a = math.pow(10, gain! / 40).toDouble();
        final sum = a + 1 / a;
        final s = explicitQ == null
            ? (slope ?? 10.8) / 12
            : 1 / (1 + (1 / (q * q) - 2) / sum);
        if (explicitQ == null) q = 1 / math.sqrt(sum * (1 / s - 1) + 2);
        if ((code == 'LS' || code == 'HS') &&
            (slope != null || explicitQ != null)) {
          final shift = math.pow(10, gain.abs() / (80 * s)).toDouble();
          hz *= code == 'LS' ? shift : 1 / shift;
        }
      } else if (slope != null) {
        return null;
      }
      if (!_in(hz, 20, 24000) || !_in(q, 0.1, 30)) return null;
      final hint = explicitChannel ? null : _hint.firstMatch(comment);
      bands.add(
        ParametricEqBand(
          id: 'apo_${bands.length}',
          type: type,
          freqHz: hz,
          gainDb: gain ?? 0,
          q: q,
          enabled: m[1]!.toUpperCase() == 'ON',
          channel: hint == null ? channel : EqChannel.fromId(hint[1]),
        ),
      );
    }
    if (bands.isEmpty && preamp == null) return null;
    return ImportedEqPreset(
      name: name ?? fallbackName,
      eqMode: EqMode.parametric,
      preampDb: preamp ?? 0,
      parametricBands: List.unmodifiable(bands),
      originalApo: rawText,
    );
  }

  static List<ImportedEqPreset> parseAny(
    String rawText, {
    String fallbackName = 'Imported Preset',
  }) {
    final s = rawText.trim();
    if (s.startsWith('{') || s.startsWith('[')) {
      return parsePresetJson(s, fallbackName: fallbackName);
    }
    final p = parseEqualizerApoTxt(rawText, fallbackName: fallbackName);
    return [if (p != null) p];
  }

  /// Exports Skift's entire Equalizer settings (active EQ/Tone/Bass/Treble/
  /// Preamp/Limiter/Lab/Stereo/AutoEQ + all saved presets + all device rules).
  static String exportFullEqualizerJson(
    AudioFxState fx, {
    DeviceEqAssignment? globalAssignment,
  }) {
    final current = CustomFxPreset(
      id: fx.activeSavedPresetId ?? 'current',
      name: fx.activeSavedPreset?.name ?? fx.activeEqPresetLabel,
      speed: fx.speed,
      pitch: fx.pitch,
      tapeVarispeed: fx.tapeVarispeed,
      tapeWobble: fx.tapeWobble,
      vinylCrackle: fx.vinylCrackle,
      reverbSpace: fx.reverbSpace,
      reverbWet: fx.reverbWet,
      reverbDecay: fx.reverbDecay,
      reverbPreDelayMs: fx.reverbPreDelayMs,
      reverbHfDampingHz: fx.reverbHfDampingHz,
      delayPingPong: fx.delayPingPong,
      delayMix: fx.delayMix,
      delayTimeMs: fx.delayTimeMs,
      delayFeedback: fx.delayFeedback,
      delayToneHz: fx.delayToneHz,
      stutterShape: fx.stutterShape,
      stutterDepth: fx.stutterDepth,
      stutterRateHz: fx.stutterRateHz,
      autoPanDepth: fx.autoPanDepth,
      autoPanRateHz: fx.autoPanRateHz,
      bassGainDb: fx.bassGainDb,
      bassFreqHz: fx.bassFreqHz,
      bassQ: fx.bassQ,
      trebleGainDb: fx.trebleGainDb,
      trebleFreqHz: fx.trebleFreqHz,
      trebleQ: fx.trebleQ,
      spatial8d: fx.spatial8d,
      stereoPan: fx.stereoPan,
      orbit8dSpeedHz: fx.orbit8dSpeedHz,
      eqEnabled: fx.eqEnabled,
      toneEnabled: fx.toneEnabled,
      autoEqEnabled: fx.autoEqEnabled,
      autoEq: fx.selectedAutoEq,
      eqBands: List<double>.from(fx.eqBands),
      eqMode: fx.eqMode,
      graphicBandCount: fx.graphicBandCount,
      graphicBands: List<double>.from(fx.activeGraphicGains),
      parametricBands: List<ParametricEqBand>.from(fx.parametricBands),
      lab: fx.lab,
      presetSource: fx.presetSource,
      preampDb: fx.preampDb,
      autoPreamp: fx.autoPreamp,
      limiterEnabled: fx.limiterEnabled,
      limiterThresholdDb: fx.limiterThresholdDb,
      monoDownmix: fx.monoDownmix,
      swapChannels: fx.swapChannels,
      monoMode: fx.monoMode,
      monoBassHz: fx.monoBassHz,
      stereoExpander: fx.stereoExpander,
      centerFocusDb: fx.centerFocusDb,
      crossfeedLevel: fx.crossfeedLevel,
      crossfeedPreset: fx.crossfeedPreset,
      autoIspHeadroom: fx.autoIspHeadroom,
      filterType: fx.filterType,
      filterCutoffNorm: fx.filterCutoffNorm,
      filterResonanceQ: fx.filterResonanceQ,
      overdrive: fx.overdrive,
      bitcrusher: fx.bitcrusher,
      chorusMix: fx.chorusMix,
      chorusRateHz: fx.chorusRateHz,
      compPreset: fx.compPreset,
      compMix: fx.compMix,
      compThresholdDb: fx.compThresholdDb,
      compRatio: fx.compRatio,
      compMakeupDb: fx.compMakeupDb,
      compAttackMs: fx.compAttackMs,
      compReleaseMs: fx.compReleaseMs,
      stereoWidth: fx.stereoWidth,
    );
    final assignments = <String, dynamic>{
      for (final entry in fx.deviceAssignments.entries)
        entry.key: entry.value.toJson(),
      if (globalAssignment != null) 'global': globalAssignment.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      'format': SkiftEqualizerBackup.formatId,
      'version': SkiftEqualizerBackup.currentVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'current': current.toJson(),
      'savedPresets':
          fx.savedPresets.map((p) => p.toJson()).toList(growable: false),
      'deviceAssignments': assignments,
    });
  }

  /// Parses a full Skift Equalizer settings backup JSON exported by
  /// [exportFullEqualizerJson]. Returns null for non-backup or malformed input.
  static SkiftEqualizerBackup? parseFullEqualizerJson(String rawText) {
    final s = rawText.trim();
    if (!s.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(s);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['format'] != SkiftEqualizerBackup.formatId &&
          decoded['format'] != 'larrbi_eq_settings') return null;
      final version = (decoded['version'] as num?)?.toInt();
      if (version == null || version < 1 || version > 10) return null;
      final rawCurrent = decoded['current'];
      if (rawCurrent is! Map<String, dynamic>) return null;
      final current = CustomFxPreset.fromJson(rawCurrent);

      final savedPresets = <CustomFxPreset>[];
      final rawPresets = decoded['savedPresets'];
      if (rawPresets != null) {
        if (rawPresets is! List) return null;
        for (final item in rawPresets) {
          if (item is! Map<String, dynamic>) return null;
          final parsed = CustomFxPreset.fromJson(item);
          if (parsed.name.trim().isNotEmpty) savedPresets.add(parsed);
        }
      }

      final assignments = <String, DeviceEqAssignment>{};
      DeviceEqAssignment? globalAssignment;
      final rawAssignments = decoded['deviceAssignments'];
      if (rawAssignments != null) {
        if (rawAssignments is! Map) return null;
        for (final entry in rawAssignments.entries) {
          final key = entry.key.toString();
          final val = entry.value;
          if (val is! Map<String, dynamic>) return null;
          final a = DeviceEqAssignment.fromJson(val);
          if (key == 'global') {
            globalAssignment = a;
          } else if (key.isNotEmpty) {
            assignments[key] = a;
          }
        }
      }

      return SkiftEqualizerBackup(
        version: version,
        current: current,
        savedPresets: List<CustomFxPreset>.unmodifiable(savedPresets),
        deviceAssignments: Map<String, DeviceEqAssignment>.unmodifiable(
          assignments,
        ),
        globalAssignment: globalAssignment,
        exportedAtIso: decoded['exportedAt'] as String?,
      );
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }

  // Retain extension fields, masks and precision for unedited file transfer.
  static String exportPresets(
    List<ImportedEqPreset> presets, {
    bool? single,
  }) {
    final objects = presets.map((p) {
      if (p.originalJson != null) return p.originalJson!;
      return _object(
        AudioFxState(
          eqEnabled: p.eqEnabled ?? true,
          toneEnabled: p.toneEnabled ?? true,
          eqMode: p.eqMode,
          preampDb: p.preampDb,
          autoPreamp: p.autoPreamp ?? false,
          limiterEnabled: p.limiterEnabled ?? true,
          limiterThresholdDb: p.limiterThresholdDb ?? 0.0,
          graphicBands: p.graphicBands,
          graphicBandCount: p.graphicBandCount,
          parametricBands: p.parametricBands,
          bassGainDb: p.bassGainDb ?? 0.0,
          bassFreqHz: p.bassFreqHz ?? 90.0,
          bassQ: p.bassQ ?? 0.8,
          trebleGainDb: p.trebleGainDb ?? 0.0,
          trebleFreqHz: p.trebleFreqHz ?? 10000.0,
          trebleQ: p.trebleQ ?? 0.6,
          lab: p.lab ?? const SoundLabOptions(),
          autoEqEnabled: p.autoEqEnabled ?? true,
          selectedAutoEq: p.autoEq,
          stereoPan: p.stereoPan ?? 0.0,
          stereoWidth: p.stereoWidth ?? 1.0,
          monoDownmix: p.monoDownmix ?? false,
          swapChannels: p.swapChannels ?? false,
          monoMode: p.monoMode ?? MonoMixMode.sum,
          monoBassHz: p.monoBassHz ?? 0.0,
          stereoExpander: p.stereoExpander ?? 0.0,
          centerFocusDb: p.centerFocusDb ?? 0.0,
          crossfeedLevel: p.crossfeedLevel ?? 0.0,
          crossfeedPreset: p.crossfeedPreset ?? 'default',
          autoIspHeadroom: p.autoIspHeadroom ?? false,
          filterType: p.filterType ?? SweepFilterType.off,
          filterCutoffNorm: p.filterCutoffNorm ?? 1.0,
          filterResonanceQ: p.filterResonanceQ ?? 1.0,
        ),
        p.name,
      );
    }).toList();
    if (single ?? (presets.length == 1 && presets.first.singleObject)) {
      return jsonEncode(objects.single);
    }
    return jsonEncode(objects);
  }

  static Map<String, dynamic> _object(AudioFxState fx, String name) {
    final peq = fx.eqMode == EqMode.parametric;
    final bands = peq ? fx.parametricBands : _graphic(fx);
    Map<String, dynamic> tone(int id, double freq, double q, double gain) =>
        {'type': id, 'frequency': freq, 'q': q, 'gain': gain, 'channels': 0};
    return {
      'name': name.trim().isEmpty ? 'Skift Preset' : name.trim(),
      'parametric': peq,
      'preamp': fx.effectivePreampDb,
      'bands': [
        tone(0, fx.bassFreqHz, fx.bassQ, fx.bassGainDb),
        tone(1, fx.trebleFreqHz, fx.trebleQ, fx.trebleGainDb),
        for (final b in bands)
          {
            'type': b.type == ParametricFilterType.peaking
                ? 2
                : b.type.wireTypeId,
            'channels': b.channel.wireChannelId,
            'frequency': b.freqHz,
            'gain': b.gainDb,
            'q': peq ? b.q : 0.0,
            if (!b.enabled) 'enabled': false,
          },
      ],
      'skift': <String, dynamic>{
        'eqEnabled': fx.eqEnabled,
        'toneEnabled': fx.toneEnabled,
        'autoPreamp': fx.autoPreamp,
        'limiterEnabled': fx.limiterEnabled,
        'limiterThresholdDb': fx.limiterThresholdDb,
        'lab': fx.lab.toJson(),
        'autoEqEnabled': fx.autoEqEnabled,
        if (fx.selectedAutoEq != null) 'autoEq': fx.selectedAutoEq!.toJson(),
        'stereoPan': fx.stereoPan,
        'stereoWidth': fx.stereoWidth,
        'monoDownmix': fx.monoDownmix,
        'swapChannels': fx.swapChannels,
        'monoMode': fx.monoMode.id,
        'monoBassHz': fx.monoBassHz,
        'stereoExpander': fx.stereoExpander,
        'centerFocusDb': fx.centerFocusDb,
        'crossfeedLevel': fx.crossfeedLevel,
        'crossfeedPreset': fx.crossfeedPreset,
        'autoIspHeadroom': fx.autoIspHeadroom,
        'filterType': fx.filterType.id,
        'filterCutoffNorm': fx.filterCutoffNorm,
        'filterResonanceQ': fx.filterResonanceQ,
      },
    };
  }

  static String exportPresetJson(
    AudioFxState fx, {
    required String presetName,
    bool? single,
  }) {
    final original = _unchanged(fx);
    final obj = original?.originalJson == null
        ? _object(fx, presetName)
        : {
            ...original!.originalJson!,
            if (original.name != presetName) 'name': presetName,
          };
    return jsonEncode(
      (single ?? original?.singleObject ?? false) ? obj : [obj],
    );
  }

  static List<ImportedEqPreset> parsePresetJson(
    String rawJson, {
    String fallbackName = 'Imported EQ Preset',
  }) {
    try {
      final root = jsonDecode(rawJson);
      final items = root is List ? root : [root];
      final presets = <ImportedEqPreset>[];
      for (final item in items) {
        if (item is! Map<String, dynamic>) return [];
        final p = _parseObject(item, fallbackName, root is Map);
        if (p == null) return [];
        presets.add(p);
      }
      return presets;
    } on FormatException {
      return [];
    }
  }

  static ImportedEqPreset? _parseObject(
    Map<String, dynamic> obj,
    String fallback,
    bool single,
  ) {
    double number(dynamic o, [double? fallback]) {
      if (o == null && fallback != null) return fallback;
      if (o is num && o.isFinite) return o.toDouble();
      throw const FormatException('Expected a finite number');
    }

    bool flag(dynamic o) {
      if (o is bool) return o;
      if (o == 0 || o == 1) return o == 1;
      throw const FormatException('Expected boolean');
    }

    final bands = obj['bands'];
    if (bands is! List || bands.isEmpty || bands.length > 67) return null;
    final peq = flag(obj['parametric'] ?? (bands.first is Map));
    final preamp = number(obj['preamp'], 0);
    if (!_in(preamp, -24, 24)) return null;
    Map<String, dynamic> at(int i) => i < bands.length && bands[i] is Map
        ? bands[i] as Map<String, dynamic>
        : const {};
    double freq(Map<dynamic, dynamic> b, double defaultHz) =>
        number(b['frequency'] ?? b['freq'] ?? b['freqHz'], defaultHz);
    final hasTone = at(0)['type'] == 0 && at(1)['type'] == 1;
    // Older Skift exports inserted a synthetic preamp ahead of both knobs.
    final legacy = hasTone &&
        at(2)['type'] == 2 &&
        freq(at(1), 10000) < 400 &&
        freq(at(2), 0) > 4000 &&
        at(0)['gain'] == preamp;
    final start = legacy
        ? 3
        : hasTone
            ? 2
            : 0;
    final count = bands.length - start;
    if (count > 64 || !peq && !GraphicEqLayouts.validCount(count)) return null;
    Map<dynamic, dynamic> knob(String name, int i) {
      final v = obj[name];
      return hasTone
          ? at(i + (legacy ? 1 : 0))
          : v is Map
              ? v
              : v is num
                  ? {'gain': v}
                  : const {};
    }

    final bass = knob('bass', 0), treble = knob('treble', 1);
    final freqs = GraphicEqLayouts.freqsForCount(count);
    final parsed = <ParametricEqBand>[];
    for (var i = 0; i < count; i++) {
      final raw = bands[i + start];
      final b = raw is num && !peq ? {'gain': raw} : raw;
      if (b is! Map) return null;
      final type = b['type'] ?? 2;
      final mask = b['channels'] ?? b['channelMask'] ?? b['channel'] ?? 0;
      if (!const {0, 1, 2, 3, 'L', 'R', 'left', 'right', 'stereo', 'all'}
          .contains(mask)) {
        return null;
      }
      if (type is num &&
          !const {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10}.contains(type)) {
        return null;
      }
      if (type is! num &&
          !ParametricFilterType.values
              .any((t) => t.id == type || t.apoCode == type)) {
        return null;
      }
      final filter = type == 0
          ? ParametricFilterType.lowShelf
          : type == 1
              ? ParametricFilterType.highShelf
              : ParametricFilterType.fromWireId(type);
      final hz = freq(b, peq ? 0 : freqs[i]);
      final q = !peq && b['q'] == 0
          ? GraphicEqLayouts.qForCount(count)
          : number(b['q'], peq ? 1.41 : GraphicEqLayouts.qForCount(count));
      final gain = number(b['gain'], filter.usesGain ? null : 0);
      if (!_in(hz, 10, 24000) || !_in(gain, -36, 36) || !_in(q, 0.1, 30)) {
        return null;
      }
      parsed.add(
        ParametricEqBand(
          id: 'pa_$i',
          type: filter,
          freqHz: hz,
          gainDb: gain,
          q: q,
          channel: EqChannel.fromWireId(mask),
          enabled: flag(b['enabled'] ?? b['on'] ?? true) &&
              !flag(b['disabled'] ?? false),
        ),
      );
    }
    final extensionData = obj['skift'] ?? obj['larrbi'];
    final ext = extensionData is Map<String, dynamic> ? extensionData : null;
    double? optNum(String k, double lo, double hi) {
      final raw = ext?[k];
      if (raw is num && raw.isFinite) return raw.toDouble().clamp(lo, hi);
      return null;
    }

    bool? optBool(String k) {
      final raw = ext?[k];
      return raw is bool ? raw : null;
    }

    final filterId = ext?['filterType']?.toString();
    final parsedFilter = filterId == null
        ? null
        : SweepFilterType.values.firstWhere(
            (e) => e.id == filterId,
            orElse: () => SweepFilterType.off,
          );
    return ImportedEqPreset(
      name: obj['name'] is String ? obj['name'] as String : fallback,
      eqMode: peq ? EqMode.parametric : EqMode.graphic,
      preampDb: preamp,
      graphicBandCount: peq ? 10 : count,
      graphicBands:
          peq ? const [] : List.unmodifiable(parsed.map((b) => b.gainDb)),
      parametricBands: List.unmodifiable(parsed),
      bassGainDb:
          bass.isEmpty ? null : number(bass['gain'], 0).clamp(0.0, 15.0),
      bassFreqHz:
          bass.isEmpty ? null : freq(bass, 90).clamp(20.0, 250.0),
      bassQ: bass.isEmpty ? null : number(bass['q'], 0.8).clamp(0.1, 2.0),
      trebleGainDb:
          treble.isEmpty ? null : number(treble['gain'], 0).clamp(0.0, 15.0),
      trebleFreqHz:
          treble.isEmpty ? null : freq(treble, 10000).clamp(5000.0, 15000.0),
      trebleQ:
          treble.isEmpty ? null : number(treble['q'], 0.6).clamp(0.1, 2.0),
      eqEnabled: optBool('eqEnabled'),
      toneEnabled: optBool('toneEnabled'),
      autoPreamp: optBool('autoPreamp'),
      limiterEnabled: optBool('limiterEnabled'),
      limiterThresholdDb: optNum('limiterThresholdDb', -24.0, 0.0),
      lab: ext?['lab'] is Map
          ? SoundLabOptions.fromJson(ext!['lab'])
          : null,
      autoEqEnabled: optBool('autoEqEnabled'),
      autoEq: ext?['autoEq'] is Map<String, dynamic>
          ? AutoEqEntry.fromJson(ext!['autoEq'] as Map<String, dynamic>)
          : null,
      stereoPan: optNum('stereoPan', -1.0, 1.0),
      stereoWidth: optNum('stereoWidth', 0.0, 2.0),
      monoDownmix: optBool('monoDownmix'),
      swapChannels: optBool('swapChannels'),
      monoMode: ext?['monoMode'] is String
          ? MonoMixMode.fromId(ext!['monoMode'] as String)
          : null,
      monoBassHz: optNum('monoBassHz', 0.0, 300.0),
      stereoExpander: optNum('stereoExpander', 0.0, 1.0),
      centerFocusDb: optNum('centerFocusDb', -6.0, 6.0),
      crossfeedLevel: optNum('crossfeedLevel', 0.0, 1.0),
      crossfeedPreset: ext?['crossfeedPreset'] as String?,
      autoIspHeadroom: optBool('autoIspHeadroom'),
      filterType: parsedFilter,
      filterCutoffNorm: optNum('filterCutoffNorm', 0.0, 1.0),
      filterResonanceQ: optNum('filterResonanceQ', 0.5, 18.0),
      originalJson: obj,
      singleObject: single,
    );
  }
}
