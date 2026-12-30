part of 'boombox_deck.dart';

/// One kick pushes the cones forward, followed by a slightly slower recoil
/// of the heavier cabinet. Both return to rest before the next 150 BPM beat.
class BassExplosion extends AnimationController {
  BassExplosion({required super.vsync})
      : super(value: 1, duration: const Duration(milliseconds: 340));

  double strength = 0;
  double stereoBias = 0;

  double get punch => _response(7);
  double get recoil => _response(4.5);

  double _response(double rate) {
    final t = value;
    final x = rate * t;
    return strength * x * math.exp(1 - x) * (1 - t * t);
  }

  void fire(double amount, {required bool soft, double stereoBias = 0}) {
    if (amount <= 0) return;
    strength = amount.clamp(0.0, 1.0) * (soft ? .52 : 1);
    this.stereoBias = stereoBias.clamp(-1.0, 1.0);
    forward(from: 0);
  }

  void silence() => value = 1;
}
