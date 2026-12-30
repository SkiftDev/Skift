import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/player/widgets/horizon_ambient.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final hz in [60, 90, 120, 144]) {
    test('Horizon light completes 135 updates in nine seconds at $hz Hz', () {
      final clock = HorizonAmbientClock();
      final phases = <double>[];
      for (var i = 0; i <= hz * 9; i++) {
        final phase = clock.advance(
          Duration(microseconds: (i * 1000000 / hz).round()),
        );
        if (phase != null) phases.add(phase);
      }
      expect(phases, hasLength(135));
      expect(phases.toSet(), hasLength(135));
      expect(phases.last, 0);
    });
  }

  test('Late frames skip ahead and pause preserves fractional time', () {
    final clock = HorizonAmbientClock();
    expect(clock.advance(const Duration(milliseconds: 3050)), 45 / 135);
    clock.hold();
    expect(clock.advance(Duration.zero), isNull);
    expect(clock.advance(const Duration(milliseconds: 17)), 46 / 135);
  });

  test('Clip and rim reuse one cycle until viewport or layout changes', () {
    final cache = HorizonCurveCache();
    const size = Size(390, 844);
    final start = cache.frame(size, .7, 40, 0);
    for (var i = 1; i < 135; i++) {
      final sample = cache.frame(size, .7, 40, i / 135);
      expect(sample.clip, isNot(same(start.clip)));
      expect(sample.rim.getBounds(), start.rim.getBounds());
    }
    expect(cache.frame(size, .7, 40, 1).clip, same(start.clip));
    expect(cache.frame(size, .7, 40, 1).rim, same(start.rim));
    expect(cache.frame(size, .6, 40, 0).clip, isNot(same(start.clip)));
    const wide = Size(440, 390);
    final left = cache.frame(wide, 0, 0, 0, landscape: true);
    expect(left.clip.getBounds().height, wide.height);
    expect(cache.frame(wide, 0, 0, 1, landscape: true).clip, same(left.clip));
    expect(cache.frame(size, .7, 40, 0).clip, isNot(same(start.clip)));
  });

  test('Feathered rim and light reuse shaders until color or size changes', () {
    final cache = HorizonCurveCache();
    const size = Size(390, 844);
    final rect = Offset.zero & size;
    final paints = cache.strokes(rect, Colors.blue);
    expect(paints.every((p) => p.maskFilter == null), isTrue);
    expect(cache.strokes(rect, Colors.blue), same(paints));
    final oldShader = paints.first.shader!;
    final changed = cache.strokes(rect, Colors.red);
    expect(oldShader.debugDisposed, isTrue);
    expect(cache.strokes(rect.inflate(4), Colors.red), isNot(same(changed)));
    final lights = HorizonSheenCache();
    lights.prepare(size, Colors.blue, Colors.black);
    final orb = lights.first.shader;
    lights.prepare(size, Colors.blue, Colors.black);
    expect(lights.first.shader, same(orb));
    lights.prepare(size, Colors.blue, Colors.white);
    expect(lights.first.shader, isNot(same(orb)));
    final sheen = lights.sheen.shader;
    lights.prepare(const Size(420, 890), Colors.blue, Colors.white);
    expect(sheen!.debugDisposed, isTrue);
    final last = lights.sheen.shader!;
    lights.dispose();
    expect(last.debugDisposed, isTrue);
    cache.dispose();
  });
}
