/// Absolute elapsed-time buckets retain fractional frames across refresh rates.
/// Late frames skip missed emissions instead of trying to catch up in bursts.
class VinylCadence {
  int? _originUs;
  int _lastUs = 0;

  void reset() {
    _originUs = null;
    _lastUs = 0;
  }

  static int _bucket(int us, int hz) => (us * hz + hz ~/ 2) ~/ 1000000;

  ({double seconds, bool visualizer, bool ambient})? advance(Duration elapsed) {
    final now = elapsed.inMicroseconds;
    final us = now - (_originUs ??= now);
    final previous = _lastUs;
    if (_bucket(us, 30) == _bucket(previous, 30)) return null;
    _lastUs = us;
    return (
      seconds: (us - previous) / 1e6,
      visualizer: _bucket(us, 15) != _bucket(previous, 15),
      ambient: _bucket(us, 10) != _bucket(previous, 10),
    );
  }
}
