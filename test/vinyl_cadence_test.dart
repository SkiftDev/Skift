import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/player/widgets/vinyl_cadence.dart';

void main() {
  for (final hz in [60, 90, 120, 144]) {
    test('Vinyl cadence stays at 30/15/10 over 10 seconds at $hz Hz', () {
      final cadence = VinylCadence();
      var platter = 0;
      var visualizer = 0;
      var ambient = 0;
      var seconds = 0.0;
      for (var frame = 0; frame <= hz * 10; frame++) {
        final now = Duration(microseconds: (frame * 1000000 / hz).round());
        final tick = cadence.advance(now);
        if (tick == null) continue;
        platter++;
        seconds += tick.seconds;
        if (tick.visualizer) visualizer++;
        if (tick.ambient) ambient++;
      }
      expect([platter, visualizer, ambient], [300, 150, 100]);
      expect(seconds, closeTo(10, 1e-8));
    });
  }

  test('late frames skip missed emissions and resume starts a fresh epoch', () {
    final cadence = VinylCadence();
    expect(cadence.advance(Duration.zero), isNull);
    expect(cadence.advance(const Duration(milliseconds: 32)), isNull);
    final tick = cadence.advance(const Duration(milliseconds: 185))!;
    expect(tick.seconds, closeTo(0.185, 1e-8));
    expect(tick.ambient && tick.visualizer, isTrue);
    expect(cadence.advance(const Duration(milliseconds: 186)), isNull);
    cadence.reset();
    expect(cadence.advance(const Duration(seconds: 30)), isNull);
    expect(cadence.advance(const Duration(milliseconds: 30016)), isNull);
    final first = cadence.advance(const Duration(milliseconds: 30034))!;
    expect(first.seconds, closeTo(0.034, 1e-8));
    expect(first.ambient || first.visualizer, isFalse);
  });
}
