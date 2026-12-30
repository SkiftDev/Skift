import 'dart:math' as math;

/// Only a sharp low-frequency attack can move the cabinet. The cones keep
/// their own continuous response, including during sustained bass notes.
class BassDropDetector {
  double? _last;
  double _previous = 0, _next = 0, _reference = 0;

  void reset() => _last = null;

  double sample(double now, double pressure, double onset, {double? level}) {
    final elapsed = now - (_last ?? now);
    _last = now;
    final rise = pressure - _previous;
    _previous = pressure;
    if (elapsed <= 0 || elapsed > .5) {
      _reference = level ?? .26;
      _next = now + .2;
      return 0;
    }

    // The Android tap is after gain. Measure bass against the recent stereo
    // RMS peak, with a floor so boosting quiet passages cannot amplify hiss.
    _reference = math.max(level ?? .26, _reference * math.exp(-elapsed / 1.2));
    final scale = _reference.clamp(.024, .30);
    final bass = pressure / scale;
    final edge = rise / scale;
    // An onset can land a frame before peak pressure. A strong edge still
    // counts when the short native transient falls between two reads.
    if (now < _next ||
        bass < .62 ||
        edge < .14 ||
        (onset < scale * .32 && edge < .42)) {
      return 0;
    }
    _next = now + .24;
    return (.55 + (bass - .62) * .50 + edge * .22).clamp(.55, 1.0);
  }
}

/// One voice coil. Input is linear bass amplitude and a positive onset
/// measured at the speaker clock. No free-running animation or BPM estimate.
class WooferResponse {
  double _reference = .16, _floor = 0, _pressure = 0;
  double _velocity = 0, _impulse = 0, _age = 0, _refractory = 0;
  double travel = 0, light = 0;

  void reset() {
    _reference = .16;
    _floor = _pressure = _velocity = _impulse = _age = _refractory = 0;
    travel = light = 0;
  }

  void sample(double pressure, double onset) {
    // Follow mastering level slowly. A quiet mix can still move the cone,
    // while the absolute gate keeps hiss and compressor tails at rest.
    _reference =
        math.max(.065, math.max(pressure, _reference * math.exp(-_age * .85)));
    _age = 0;
    final aboveGate = math.max(0.0, pressure - .0035);
    final normalized = (aboveGate / _reference).clamp(0.0, 1.0);
    _pressure = math.sqrt(normalized);
    final rise = (normalized - _floor * 1.25 - .06).clamp(0.0, 1.0);
    final strike = math.max(rise, onset * .58 / _reference);
    if (_refractory <= 0 && strike > .16 && aboveGate > .002) {
      _impulse = math.sqrt(strike.clamp(0.0, 1.0));
      _velocity += _impulse * 24;
      _refractory = .09;
    }
  }

  /// Legacy Android builds only supply the log FFT. Undo its dB scaling
  /// before measuring changes so a constant bar height never pulses.
  void spectrum(List<double> bands) {
    sample(spectrumPressure(bands), 0);
  }

  static double spectrumPressure(List<double> bands) {
    double peak = 0;
    for (var i = 0; i < 11; i++) {
      peak = math.max(peak, bands[i]);
    }
    // The native Blackman window has a coherent gain of .42. Only the
    // positive half of each real sinusoid appears in a single FFT bin.
    final magnitude = math.pow(10, (72 * peak - 88) / 20).toDouble();
    return magnitude * 2 / .42;
  }

  void advance(double dt) {
    _age += dt;
    _refractory -= dt;
    if (_age > .09) _pressure = 0;
    _floor += (_pressure * _pressure - _floor) * (1 - math.exp(-dt * 14));
    final steps = (dt * 240).ceil();
    if (steps == 0) return;
    final h = dt / steps;
    final decay = math.exp(-h * 22);
    for (int i = 0; i < steps; i++) {
      final target = .44 * _pressure + .66 * _impulse;
      _velocity += (2200 * (target - travel) - 46 * _velocity) * h;
      travel = (travel + _velocity * h).clamp(-.13, 1.0);
      _impulse *= decay;
    }
    light = (.42 * _pressure + .57 * travel + _impulse * .55).clamp(0.0, 1.0);
    if (_pressure == 0 && travel.abs() < .001 && _velocity.abs() < .04) {
      travel = light = _velocity = _impulse = 0;
    }
  }
}
