import 'dart:math' as math;

import '../models/audio_fx_state.dart';
import 'skift_eq_codec.dart';

/// Live hardware DSP context needed so tuning headroom and `dspBorderGain`
/// tapering match the native C++ engine (`NativeSoundLab` + `engine.cpp`).
class TuningDspContext {
  const TuningDspContext({
    this.dvcActive,
    this.masterVolumeDb = 0.0,
    this.volumeBoost = 1.0,
  });

  /// Actual native DVC pairing state (`null` falls back to `fx.lab.dvcEnabled`).
  final bool? dvcActive;
  final double masterVolumeDb;
  final double volumeBoost;

  bool isDvcActive(AudioFxState fx) => dvcActive ?? fx.lab.dvcEnabled;

  double noDvcHeadroomDb(AudioFxState fx) =>
      isDvcActive(fx) ? 0.0 : fx.lab.noDvcHeadroomDb.clamp(-24.0, 0.0);

  double get volumeBoostDb => volumeBoost > 1.005
      ? 20.0 * math.log(volumeBoost.clamp(1.0, 2.0)) / math.ln10
      : 0.0;

  double effectiveMasterDb(AudioFxState fx) => isDvcActive(fx)
      ? masterVolumeDb.clamp(-200.0, 10.0)
      : (masterVolumeDb + volumeBoostDb).clamp(-200.0, 10.0);
}

enum TuningGoal {
  bass('Stronger bass', 'Adds weight to kick drums and bass below 135 Hz.'),
  vocals(
    'Clearer vocals',
    'Lifts voices around 2.3 kHz and trims muddy low mids.',
  ),
  space(
    'Wider soundstage',
    'Brings out the differences between the left and right channels.',
  ),
  soft('Softer treble', 'Reduces sharp cymbals and S sounds above 5.4 kHz.'),
  natural(
    'More natural sound',
    'Moves EQ gains closer to flat. Headphone correction and tone stay in place.',
  );

  const TuningGoal(this.label, this.description);
  final String label;
  final String description;

  static const double _butterworthQ = 0.70710678;

  int _newParametricSlotsNeeded(List<ParametricEqBand> bands) {
    bool hasId(String id, ParametricFilterType type) =>
        bands.any((b) => b.id == id && b.type == type);
    return switch (this) {
      bass => hasId('tune_bass_135', ParametricFilterType.lowShelf) ? 0 : 1,
      vocals => (hasId('tune_vocals_320', ParametricFilterType.peaking)
              ? 0
              : 1) +
          (hasId('tune_vocals_2300', ParametricFilterType.peaking) ? 0 : 1),
      soft => hasId('tune_soft_5400', ParametricFilterType.highShelf) ? 0 : 1,
      natural || space => 0,
    };
  }

  String? unavailable(AudioFxState fx) {
    if (this == space &&
        (fx.monoDownmix ||
            fx.spatial8d ||
            fx.stereoWidth >= 2 ||
            fx.stereoWidth + 2 * fx.stereoExpander >= 3)) {
      return 'Use stereo with 8D off and leave room to increase width.';
    }
    if (this == natural) {
      final hasGain = fx.eqMode == EqMode.graphic
          ? fx.activeGraphicGains.any((g) => g.abs() > .05)
          : fx.parametricBands
              .any((b) => b.enabled && b.type.usesGain && b.gainDb.abs() > .05);
      if (!fx.eqEnabled || !hasGain) return 'Your EQ gains are already flat.';
    } else if (this != space &&
        fx.eqEnabled &&
        fx.eqMode == EqMode.parametric &&
        fx.parametricBands.length +
                _newParametricSlotsNeeded(fx.parametricBands) >
            64) {
      return 'Free up space for new filters in the parametric EQ.';
    }
    return null;
  }

  double _targetDeltaDb(double hz, double amount) {
    double bell(double center) {
      final octaves = math.log(hz / center) / math.ln2;
      return math.exp(-.5 * octaves * octaves);
    }

    return switch (this) {
          bass => 3.0 / (1.0 + math.pow(hz / 135.0, 3)),
          vocals => 2.5 * bell(2300.0) - 1.2 * bell(320.0),
          soft => -3.0 / (1.0 + math.pow(5400.0 / hz, 3)),
          natural || space => 0.0,
        } *
        amount;
  }

  /// Solves graphic band slider gains for Skift EQ Stage 2 parallel BP bank
  /// so the delivered acoustic delta matches [_targetDeltaDb] consistently
  /// across 5..32 bands without over-summing or parallel phase cancellation.
  List<double> _solveParallelGraphic(
    List<double> centers,
    List<double> oldGains,
    int bandCount,
    double amount,
  ) {
    final n = centers.length;
    if (n == 0) return const <double>[];
    final q = GraphicEqLayouts.qForCount(bandCount);
    const sr = EqResponseMath.defaultSampleRate;
    const bandMax = 15.0;

    final baseFilters = List<BiquadCoeffs>.generate(
      n,
      (i) => EqResponseMath.computeBiquadCoeffs(
        type: ParametricFilterType.bandPass,
        centerFreqHz: centers[i],
        gainDb: 0.0,
        q: q,
        sampleRate: sr,
      ),
      growable: false,
    );
    final matrix = List<List<({double re, double im})>>.generate(
      n,
      (j) => List<({double re, double im})>.generate(
        n,
        (i) => baseFilters[i].evalComplex(centers[j], sr),
        growable: false,
      ),
      growable: false,
    );

    List<({double re, double im})> evalAtCenters(List<double> gains) {
      final ks = List<double>.generate(
        n,
        (i) => EqResponseMath.parallelScaleK(
          (gains[i] / 15.0).clamp(-1.0, 1.0) * bandMax,
        ),
        growable: false,
      );
      return List<({double re, double im})>.generate(
        n,
        (j) {
          var re = 1.0;
          var im = 0.0;
          final row = matrix[j];
          for (var i = 0; i < n; i++) {
            final k = ks[i];
            if (k == 0.0) continue;
            re += k * row[i].re;
            im += k * row[i].im;
          }
          return (re: re, im: im);
        },
        growable: false,
      );
    }

    final initial = evalAtCenters(oldGains);
    final targetDb = List<double>.generate(
      n,
      (j) {
        final h = initial[j];
        final magSq = (h.re * h.re + h.im * h.im).clamp(1e-8, 1e12);
        final oldDb = 10.0 * math.log(magSq) / math.ln10;
        return oldDb + _targetDeltaDb(centers[j], amount);
      },
      growable: false,
    );

    final overlap = List<double>.generate(
      n,
      (j) {
        var sum = 0.0;
        for (final h in matrix[j]) {
          if (h.re > 0.0) sum += h.re;
        }
        return math.max(1.0, sum);
      },
      growable: false,
    );

    final gains = List<double>.generate(n, (j) {
      final d = _targetDeltaDb(centers[j], amount);
      if (d.abs() < 0.05) return oldGains[j];
      return (oldGains[j] + d / overlap[j]).clamp(-15.0, 15.0);
    });

    for (var iter = 0; iter < 8; iter++) {
      final current = evalAtCenters(gains);
      for (var j = 0; j < n; j++) {
        final d = _targetDeltaDb(centers[j], amount);
        if (d.abs() < 0.05) {
          gains[j] = oldGains[j];
          continue;
        }
        final h = current[j];
        final magSq = (h.re * h.re + h.im * h.im).clamp(1e-8, 1e12);
        final curDb = 10.0 * math.log(magSq) / math.ln10;
        final err = targetDb[j] - curDb;
        // Guard against parallel BP phase inversion when stacking treble cuts.
        if (err < 0.0 && h.re < 0.25) continue;
        gains[j] = (gains[j] + (err / overlap[j]) * 0.65).clamp(-15.0, 15.0);
      }
    }
    return gains;
  }

  AudioFxState tune(AudioFxState fx, double strength) {
    if (strength <= 0) return fx;
    final reason = unavailable(fx);
    if (reason != null) throw StateError(reason);
    final amount = strength.clamp(0.0, 1.5);
    final base = fx.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      clearPresetSource: true,
    );
    if (this == space) {
      return base.copyWith(
        stereoWidth: (fx.stereoWidth + .28 * amount).clamp(0.0, 2.0),
      );
    }
    if (fx.eqEnabled && fx.eqMode == EqMode.parametric) {
      final bands = List.of(fx.parametricBands);
      void addOrUpdate(
        double hz,
        double db,
        ParametricFilterType type, {
        double q = .8,
      }) {
        final id = 'tune_${name}_${hz.toInt()}';
        final existingIndex =
            bands.indexWhere((b) => b.id == id && b.type == type);
        if (existingIndex >= 0) {
          final prev = bands[existingIndex];
          bands[existingIndex] = prev.copyWith(
            gainDb: (prev.gainDb + db * amount).clamp(-15.0, 15.0),
            q: q,
            enabled: true,
          );
          return;
        }
        var uniqueId = id;
        while (bands.any((b) => b.id == uniqueId)) {
          uniqueId += '_';
        }
        bands.add(
          ParametricEqBand(
            id: uniqueId,
            type: type,
            freqHz: hz,
            gainDb: (db * amount).clamp(-15.0, 15.0),
            q: q,
          ),
        );
      }

      switch (this) {
        case bass:
          addOrUpdate(135, 3, ParametricFilterType.lowShelf, q: _butterworthQ);
        case vocals:
          addOrUpdate(320, -1.2, ParametricFilterType.peaking);
          addOrUpdate(2300, 2.5, ParametricFilterType.peaking);
        case soft:
          addOrUpdate(
            5400,
            -3,
            ParametricFilterType.highShelf,
            q: _butterworthQ,
          );
        case natural:
          for (var i = 0; i < bands.length; i++) {
            final b = bands[i];
            if (b.enabled && b.type.usesGain) {
              bands[i] = b.copyWith(gainDb: b.gainDb * (1 - .6 * amount));
            }
          }
        case space:
          break;
      }
      return base.copyWith(parametricBands: bands);
    }

    final centers = fx.graphicCenters;
    final active = fx.activeGraphicGains;
    final oldGains = List<double>.generate(
      centers.length,
      (i) => fx.eqEnabled && i < active.length ? active[i] : 0.0,
      growable: false,
    );
    final gains = this == natural
        ? List<double>.generate(
            centers.length,
            (i) => (oldGains[i] * (1.0 - 0.6 * amount)).clamp(-15.0, 15.0),
          )
        : _solveParallelGraphic(centers, oldGains, fx.graphicBandCount, amount);
    return base.copyWith(
      eqEnabled: true,
      eqMode: EqMode.graphic,
      graphicBands: gains,
      eqBands: fx.graphicBandCount == 10
          ? gains
          : GraphicEqLayouts.resampleCurve(
              sourceFreqs: centers,
              sourceGains: gains,
              targetFreqs: GraphicEqLayouts.freqs10,
            ),
    );
  }
}

double _db(double power) => 10 * math.log(power) / math.ln10;
double _power(double db) => math.pow(10, db / 10).toDouble();
double _linear(double db) => math.pow(10, db / 20).toDouble();

class TuningCurve {
  TuningCurve._(this.fx, this.shape, this.peakDb, this.noDvcHeadroomDb);
  final AudioFxState fx;
  final List<double> shape;
  final double peakDb;
  final double noDvcHeadroomDb;
  double get headroom => -(peakDb + fx.effectivePreampDb + noDvcHeadroomDb);
  bool get risk => headroom < -.05;

  static final grid = EqResponseMath.logFrequencyGrid(144);

  static ParametricFilterType? _sweepFilterType(SweepFilterType type) =>
      switch (type) {
        SweepFilterType.lowpass => ParametricFilterType.lowPass,
        SweepFilterType.highpass => ParametricFilterType.highPass,
        SweepFilterType.bandpass => ParametricFilterType.bandPass,
        SweepFilterType.notch => ParametricFilterType.notch,
        SweepFilterType.off => null,
      };

  factory TuningCurve.measure(
    AudioFxState fx, {
    TuningDspContext dsp = const TuningDspContext(),
  }) {
    final dvc = dsp.isDvcActive(fx);
    final evalFx =
        fx.lab.dvcEnabled == dvc ? fx : fx.copyWith(lab: fx.lab.copyWith(dvcEnabled: dvc));
    final masterDb = dsp.effectiveMasterDb(fx);
    final sweepType = _sweepFilterType(fx.filterType);

    // Use the uniform log grid for display and a second grid containing narrow
    // parametric peaks (and sweep resonance if active) for compensation.
    final all = <double>[
      ...grid,
      ...EqResponseMath.peakAwareFrequencyGrid(evalFx),
      if (sweepType != null) fx.filterCutoffHz.clamp(20.0, 20000.0),
    ];
    List<double> channel(EqChannel side) =>
        EqResponseMath.evaluateResponseCurve(
          evalFx,
          freqsHz: all,
          channel: side,
          includeTone: true,
          includeAutoEq: true,
          masterVolumeDb: masterDb,
        );
    final left = channel(EqChannel.left);
    final right = evalFx.hasChannelSplitEq ? channel(EqChannel.right) : left;
    if (sweepType != null) {
      final sweep = EqResponseMath.computeBiquadCoeffs(
        type: sweepType,
        centerFreqHz: fx.filterCutoffHz.clamp(20.0, 20000.0),
        gainDb: 0.0,
        q: fx.filterResonanceQ.clamp(0.1, 18.0),
      );
      for (var i = 0; i < all.length; i++) {
        final magDb = sweep.magnitudeDbAt(all[i], EqResponseMath.defaultSampleRate);
        left[i] += magDb;
        if (!identical(right, left)) right[i] += magDb;
      }
    }

    final correction = fx.activeAutoEq?.preamp.clamp(-24.0, 12.0) ?? 0.0;
    final midLin = _linear(fx.centerFocusDb.clamp(-6.0, 6.0));
    final width = (fx.stereoWidth + 2 * fx.stereoExpander).clamp(0.0, 3.0);
    final spatialPeakLin = fx.monoDownmix
        ? math.max(1.0, midLin)
        : math.max(1.0, math.max(midLin, width));
    final spatialPeakDb = 20.0 * math.log(spatialPeakLin) / math.ln10;

    final compMix = fx.compMix.clamp(0.0, 1.0);
    final compMakeup = fx.compMakeupDb.clamp(0.0, 15.0);
    final compPeakDb = (compMix > 0.005 && compMakeup > 0.01)
        ? 20.0 *
            math.log((1.0 - compMix) + compMix * _linear(compMakeup)) /
            math.ln10
        : 0.0;
    final boostDb = dvc ? 0.0 : dsp.volumeBoostDb;

    final peak = math.max(left.reduce(math.max), right.reduce(math.max)) +
        correction +
        spatialPeakDb +
        compPeakDb +
        boostDb;
    final shape = List.generate(
      grid.length,
      (i) => _db((_power(left[i]) + _power(right[i])) / 2) + correction,
    );
    return TuningCurve._(fx, shape, peak, dsp.noDvcHeadroomDb(fx));
  }
}

/// Convert a short sample of Android's post-DSP 48-band spectrum into a
/// common reference for both sides. Neither audio nor spectrum is persisted.
class TuningReference {
  TuningReference(
    AudioFxState current, {
    List<double>? spectrum,
    this.dsp = const TuningDspContext(),
  }) : before = TuningCurve.measure(current, dsp: dsp) {
    final valid = spectrum != null &&
        spectrum.length == 48 &&
        spectrum.every((x) => x.isFinite) &&
        spectrum.any((x) => x > .01);
    sampled = valid;
    final grid = TuningCurve.grid;
    weights = List.generate(grid.length, (i) {
      final hz = grid[i];
      // De-emphasize sub-bass and give more weight to the presence range.
      final auditory = 1 /
          (1 + math.pow(65 / hz, 2)) *
          (1 + 1.5 / (1 + math.pow(1700 / hz, 4)));
      if (!valid) return auditory;
      final normalized = spectrum[i ~/ 3].clamp(0.0, 1.0);
      // Undo the starting curve. Android normalizes -88 to -16 dB.
      return auditory *
          _power(-88 + 72 * normalized - before.shape[i].clamp(-24.0, 24.0));
    });
  }
  final TuningDspContext dsp;
  final TuningCurve before;
  late final List<double> weights;
  late final bool sampled;

  double level(TuningCurve curve) {
    var energy = 0.0;
    for (var i = 0; i < weights.length; i++) {
      energy += weights[i] * _power(curve.shape[i]);
    }
    final mid = _linear(curve.fx.centerFocusDb.clamp(-6.0, 6.0));
    final width =
        (curve.fx.stereoWidth + 2 * curve.fx.stereoExpander).clamp(0.0, 3.0);
    final spatialPower = curve.fx.monoDownmix
        ? mid * mid
        : (mid * mid + width * width) / 2.0;
    return _db(energy * math.max(1e-12, spatialPower)) +
        curve.fx.effectivePreampDb +
        curve.noDvcHeadroomDb;
  }

  /// The DSP scales some filter gains with preamp. Re-evaluate after each
  /// change, reserving headroom for IIR phase dispersion and never raising
  /// manual attenuation.
  TuningCurve compensate(AudioFxState fx, {double? target}) {
    final ceiling = fx.autoPreamp ? 0.0 : math.min(0.0, fx.preampDb);
    final reserve = fx.limiterEnabled ? 1.5 : 2.5;
    final noDvc = dsp.noDvcHeadroomDb(fx);

    TuningCurve at(double preampDb) => TuningCurve.measure(
          fx.copyWith(preampDb: preampDb, autoPreamp: false),
          dsp: dsp,
        );

    var current = TuningCurve.measure(fx, dsp: dsp);
    var safeGain = ceiling.clamp(-24.0, 0.0);
    for (var i = 0; i < 8; i++) {
      final nextSafe = math
          .min(ceiling, -current.peakDb - noDvc - reserve)
          .clamp(-24.0, 0.0);
      safeGain = nextSafe;
      if (!current.fx.autoPreamp &&
          (current.fx.preampDb - nextSafe).abs() < .001) {
        break;
      }
      current = at(nextSafe);
    }

    if (target == null) return current;

    if (level(current) <= target + .001) return current;

    var low = -24.0;
    var high = safeGain;
    final floorCurve = at(low);
    if (level(floorCurve) >= target) return floorCurve;

    var best = current;
    for (var i = 0; i < 16; i++) {
      final mid = (low + high) * 0.5;
      final candidate = at(mid);
      final lvl = level(candidate);
      if ((lvl - target).abs() < (level(best) - target).abs()) {
        best = candidate;
      }
      if ((lvl - target).abs() < .001) return candidate;
      if (lvl > target) {
        high = mid;
      } else {
        low = mid;
      }
    }
    return best;
  }

  ListeningPair compare(
    TuningGoal goal,
    double first,
    double second, {
    required bool flip,
  }) {
    final strengths = flip ? [second, first] : [first, second];
    final candidates = strengths.map((s) => goal.tune(before.fx, s)).toList();
    final safe = candidates.map((fx) => compensate(fx)).toList();
    final target = safe.map(level).reduce(math.min);
    final options = [
      for (final fx in candidates) compensate(fx, target: target),
    ];
    return ListeningPair(
      strengths,
      options,
      (level(options.first) - level(options.last)).abs(),
    );
  }
}

class ListeningPair {
  const ListeningPair(this.strengths, this.options, this.differenceDb);
  final List<double> strengths;
  final List<TuningCurve> options;
  final double differenceDb;
  bool get matched => differenceDb < .15 && !options.any((r) => r.risk);
}
