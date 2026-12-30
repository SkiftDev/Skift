part of 'boombox_deck.dart';

/// The lower half is recessed into the cabinet. The upper half is the
/// inside of the lid when folded up, with room to park both loose cells.
class _BatteryBay extends StatefulWidget {
  const _BatteryBay({
    required this.finish,
    required this.batteries,
    required this.toggle,
    required this.haptics,
    required this.reduced,
  });

  final _CabinetFinish finish;
  final BoomBoxBatteries batteries;
  final ValueChanged<int>? toggle;
  final bool haptics, reduced;

  @override
  State<_BatteryBay> createState() => _BatteryBayState();
}

class _BatteryBayState extends State<_BatteryBay> {
  late bool _open = !widget.batteries.powered;

  void _lid() {
    if (widget.haptics) HapticFeedback.selectionClick();
    setState(() => _open = !_open);
  }

  void _cell(int index) {
    if (widget.haptics) HapticFeedback.lightImpact();
    widget.toggle?.call(index);
  }

  Widget _button(String id, String label, VoidCallback tap, Widget child) =>
      Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: tap,
        child: GestureDetector(
          key: Key('boombox_battery_$id'),
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final installed = [widget.batteries.left, widget.batteries.right];
    final duration =
        widget.reduced ? Duration.zero : const Duration(milliseconds: 260);
    return TweenAnimationBuilder<double>(
      duration: duration,
      curve: Curves.easeInOutCubic,
      tween: Tween(end: _open ? 1 : 0),
      builder: (_, t, __) {
        final lid = Positioned(
          top: 65,
          width: 185,
          height: 65,
          child: IgnorePointer(
            child: Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, -.0016)
                ..rotateX(t * math.pi),
              child: CustomPaint(painter: _BatteryLid(widget.finish, t > .5)),
            ),
          ),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < 2; i++)
              Positioned(
                left: 4 + i * 89,
                top: 68,
                width: 88,
                height: 59,
                child: const CustomPaint(painter: _BatterySocket()),
              ),
            // The lid covers the installed cells until it passes vertical.
            if (t > .5) lid,
            for (var i = 0; i < 2; i++)
              if (installed[i] || t > .5)
                AnimatedPositioned(
                  key: ValueKey('cell_$i'),
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  left: 11 + i * 89,
                  top: installed[i] ? 75 : 23,
                  width: 74,
                  height: 39,
                  child: Opacity(
                    opacity: installed[i] ? 1 : (t * 2 - 1),
                    child: const IgnorePointer(
                      child: CustomPaint(painter: _BatteryCell()),
                    ),
                  ),
                ),
            if (t <= .5) lid,
            if (_open)
              for (var i = 0; i < 2; i++)
                Positioned(
                  left: 4 + i * 89,
                  top: installed[i] ? 65 : 23,
                  width: 88,
                  bottom: 0,
                  child: _button(
                    '$i',
                    '${installed[i] ? "Remove" : "Insert"} battery ${i + 1}',
                    () => _cell(i),
                    const SizedBox.expand(),
                  ),
                ),
            Positioned(
              left: 0,
              right: 0,
              top: _open ? 0 : 65,
              height: _open && !widget.batteries.powered ? 23 : 65,
              child: _button(
                'cover',
                _open ? 'Close battery cover' : 'Open battery cover',
                _lid,
                const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}

void _batteryLabel(
    Canvas c, String text, double x, double y, double size, Color color,) {
  final label = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Urbanist',
        fontWeight: FontWeight.w800,
        fontSize: size,
        letterSpacing: .65,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  label.paint(c, Offset(x - label.width / 2, y - label.height / 2));
  label.dispose();
}

class _BatteryLid extends CustomPainter {
  const _BatteryLid(this.finish, this.inside);
  final _CabinetFinish finish;
  final bool inside;

  @override
  void paint(Canvas c, Size size) {
    final bounds = Offset.zero & size;
    if (inside) {
      c.translate(0, size.height);
      c.scale(1, -1);
    }
    _band(c, bounds.deflate(1), 4, [finish.bright, _black, finish.dark]);
    _band(c, bounds.deflate(2.4), 3, [
      const Color(0xff46444a),
      finish.shell,
      const Color(0xff17171a),
    ]);
    if (inside) {
      _batteryLabel(c, 'CLOSE   ▾', 92.5, 12, 8.5, _ivory);
      for (final x in [7.0, 96.0]) {
        _band(
            c, Rect.fromLTWH(x, 21, 82, 40), 4, [_black, finish.dark, _black],);
        _batteryLabel(c, 'D   1.5 V', x + 41, 41, 8, Colors.white38);
      }
    } else {
      for (final x in [25.0, 160.0]) {
        _band(c, Rect.fromLTWH(x - 13, 2, 26, 13), 2, [Colors.black, _black]);
        for (var i = 0; i < 3; i++) {
          _band(c, Rect.fromLTWH(x - 9, 4 + 2.3 * i, 18, 2), .7,
              [finish.dark, Colors.black],);
        }
      }
      for (var i = 0; i < 4; i++) {
        _band(c, Rect.fromLTWH(73, 13 + i * 3.5, 39, 2), 1,
            [Colors.white24, Colors.black87],);
      }
      _batteryLabel(c, 'BATTERY', 92.5, 37, 8, Colors.white70);
      _batteryLabel(c, 'OPEN', 92.5, 51, 7, finish.bright);
    }
  }

  @override
  bool shouldRepaint(_BatteryLid old) =>
      inside != old.inside ||
      finish.index != old.finish.index ||
      finish.blackout != old.finish.blackout;
}

class _BatterySocket extends CustomPainter {
  const _BatterySocket();

  @override
  void paint(Canvas c, Size size) {
    _band(c, (Offset.zero & size).deflate(1), 4, const [
      Color(0xff454149),
      Colors.black,
      Color(0xff27252b),
      Colors.black,
    ]);
    const nickel = [Color(0xff777379), _ivory, Color(0xff4f4b51)];
    _band(c, const Rect.fromLTWH(82, 18, 4, 23), 1, nickel);
    for (var i = 0; i < 5; i++) {
      _band(c, Rect.fromLTWH(3 + 2.4 * i, 17 + i * 1.1, 2, 25 - i * 2.2), 1,
          nickel,);
    }
    _batteryLabel(c, '−', 22, 29, 13, Colors.white54);
    _batteryLabel(c, '+', 71, 29, 13, Colors.white54);
    _batteryLabel(c, 'INSERT', 46, 29, 8, _acid);
  }

  @override
  bool shouldRepaint(_BatterySocket old) => false;
}

class _BatteryCell extends CustomPainter {
  const _BatteryCell();

  @override
  void paint(Canvas c, Size size) {
    const metal = [Color(0xff716964), _ivory, Color(0xff403c3a)];
    _band(c, const Rect.fromLTWH(66, 13, 8, 13), 2, metal);
    _band(c, const Rect.fromLTWH(0, 1, 70, 37), 4, metal);
    _band(c, const Rect.fromLTWH(2, 1, 66, 37), 3, const [
      Color(0xff392119),
      Color(0xffffd499),
      Color(0xffeb904e),
      Color(0xff9b4620),
      Color(0xff30140c),
    ]);
    _band(c, const Rect.fromLTWH(3, 1, 48, 37), 2, const [
      Color(0xff09090c),
      Color(0xff595760),
      Color(0xff212026),
      Color(0xff101014),
      Colors.black,
    ]);
    _batteryLabel(c, 'skift', 27, 17, 13, _ivory);
    _batteryLabel(c, 'D   1.5 V', 27, 29, 6, _acid);
    _batteryLabel(c, '+', 59, 19, 13, _black);
  }

  @override
  bool shouldRepaint(_BatteryCell old) => false;
}
