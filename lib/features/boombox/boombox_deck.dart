import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/skift_sound_lab_dsp.dart';

import '../player/widgets/player_artwork_boundary.dart';
import 'boombox_woofer.dart';
import 'boombox_collection.dart';

part 'boombox_controls.dart';
part 'boombox_sequence.dart';
part 'boombox_rig.dart';
part 'boombox_materials.dart';
part 'boombox_meters.dart';
part 'boombox_explosion.dart';
part 'boombox_lights.dart';
part 'boombox_turntable.dart';
part 'boombox_cabinet.dart';
part 'boombox_batteries.dart';

const boomBoxDeck = 'assets/boombox/deck.webp';
const _black = Color(0xff0b0a10),
    _ivory = Color(0xffffefda),
    _acid = Color(0xff96dc62),
    _ice = Color(0xff56d6fc),
    _fire = Color(0xffff8249);

class BoomBoxDeck extends StatefulWidget {
  const BoomBoxDeck({
    required this.running,
    required this.reduceMotion,
    required this.volume,
    required this.actions,
    required this.switches,
    required this.setVolume,
    required this.title,
    required this.haptics,
    this.lyrics,
    this.look = const DeckLook(),
    this.tape,
    this.sideB = false,
    this.flip,
    this.position,
    this.duration = Duration.zero,
    this.seek,
    this.trackId,
    this.explosion,
    this.softImpact = false,
    this.lightShow = LightShow.bass,
    this.albumColor,
    this.desk = false,
    this.batteries = const BoomBoxBatteries(),
    this.toggleBattery,
    super.key,
  })  : assert(actions.length == 3),
        assert(switches.length == 4);
  final bool running, reduceMotion, haptics;
  final double volume;
  final String title;
  final Widget? lyrics;
  final DeckLook look;
  final Mixtape? tape;
  final bool sideB;
  final VoidCallback? flip;
  final ValueListenable<Duration>? position;
  final Duration duration;
  final ValueChanged<Duration>? seek;
  final String? trackId;
  final BassExplosion? explosion;
  final bool softImpact;
  final LightShow lightShow;
  final Color? albumColor;
  final bool desk;
  final BoomBoxBatteries batteries;
  final ValueChanged<int>? toggleBattery;
  final List<DeckAction> actions;
  final List<DeckSwitch> switches;
  final ValueChanged<double>? setVolume;

  @override
  State<BoomBoxDeck> createState() => _DeckState();
}

class _DeckState extends State<BoomBoxDeck>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _dsp = SkiftSoundLabDsp();
  final _signal = _Signal();
  final _drops = BassDropDetector();
  void _clearImpact() {
    _drops.reset();
    widget.explosion?.silence();
  }

  ui.FragmentShader? _metal;
  Future<void> _loadMetal() async {
    try {
      final program =
          await ui.FragmentProgram.fromAsset('shaders/boombox_metal.frag');
      if (mounted) setState(() => _metal = program.fragmentShader());
    } catch (error) {
      // The brushed canvas plate remains visible on unsupported renderers.
      debugPrint('BoomBox metal shader unavailable: $error');
    }
  }

  PictureInfo? _mark;
  final _cones = List<ui.FragmentShader?>.filled(2, null);

  Future<void> _loadDrivers() async {
    final mark = await vg.loadPicture(
      const SvgAssetLoader('assets/brand/skift_logo_mark.svg'),
      null,
    );
    if (!mounted) {
      mark.picture.dispose();
      return;
    }
    setState(() => _mark = mark);
    try {
      final program =
          await ui.FragmentProgram.fromAsset('shaders/boombox_driver.frag');
      if (!mounted) return;
      setState(() {
        for (int i = 0; i < _cones.length; i++) {
          _cones[i] = program.fragmentShader();
        }
      });
    } catch (error) {
      debugPrint('BoomBox using canvas drivers: $error');
    }
  }

  late final _clock =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..addListener(_tick);
  Duration _last = Duration.zero, _prev = Duration.zero;
  bool _busy = false, _foreground = true, _visible = true;
  bool _open = false;
  bool _lyrics = false;
  void _toggleLyrics() => _act(() => _lyrics = !_lyrics);

  int _mode = 0, _epoch = 0;
  double? _scrub;
  Offset? _hub;
  double _angle = 0;

  void _startScrub(DragStartDetails d) {
    final point = d.localPosition;
    _hub = const Offset(23, 46);
    _angle = (point - _hub!).direction;
    _scrub = widget.position!.value.inMilliseconds.toDouble();
  }

  void _turn(DragUpdateDetails d) {
    if (_hub == null || _scrub == null) return;
    final radius = d.localPosition - _hub!;
    final delta = radius.direction - _angle;
    _angle = radius.direction;
    if (radius.distance < 4) return;
    final radians = math.atan2(math.sin(delta), math.cos(delta));
    setState(
      () => _scrub = (_scrub! + radians * 30000 / math.pi)
          .clamp(0.0, widget.duration.inMilliseconds.toDouble()),
    );
  }

  void _endScrub({bool cancel = false}) {
    if (_scrub == null) return;
    if (!cancel) {
      widget.seek?.call(Duration(milliseconds: _scrub!.round()));
      if (widget.haptics) HapticFeedback.selectionClick();
    }
    setState(() => _scrub = null);
  }

  @override
  void initState() {
    super.initState();
    _mode = widget.look.meter;
    unawaited(_loadMetal());
    unawaited(_loadDrivers());
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    _sync();
  }

  @override
  void didUpdateWidget(BoomBoxDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.look.meter != widget.look.meter) _mode = widget.look.meter;
    if (oldWidget.trackId != widget.trackId || widget.seek == null) {
      _scrub = null;
    }
    if (oldWidget.tape?.id != widget.tape?.id ||
        oldWidget.sideB != widget.sideB) {
      _open = false;
    }
    if (oldWidget.explosion != widget.explosion) {
      _drops.reset();
    }
    if (oldWidget.title != widget.title ||
        oldWidget.trackId != widget.trackId) {
      _epoch++;
      _signal.reset();
      _clearImpact();
    }
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _finish();
      _clearImpact();
    }
    _sync();
  }

  void _sync() {
    final active =
        widget.running && !widget.reduceMotion && _visible && _foreground;
    if (active && !_clock.isAnimating) {
      _last = _prev = Duration.zero;
      _clock.repeat();
    } else if (!active && _clock.isAnimating) {
      _clock.stop();
      _epoch++;
      _signal.reset();
      _clearImpact();
    }
  }

  void _tick() {
    final now = _clock.lastElapsedDuration ?? Duration.zero;
    // Cap the driver readback on high-refresh displays. One request in flight.
    if ((now - _prev).inMicroseconds < 15500) return;
    final dt = (now - _prev).inMicroseconds / 1e6;
    _signal.advance(dt);
    _prev = now;
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _busy ||
        (now - _last).inMilliseconds < 15) {
      return;
    }
    _last = now;
    unawaited(_read(_epoch));
  }

  Future<void> _read(int epoch) async {
    _busy = true;
    try {
      final data =
          await _dsp.getSpectrumBands(bands: 36, stereo: true, drivers: true);
      if (!mounted || epoch != _epoch) return;
      _signal.feed(data);
      final burst = widget.explosion;
      if (burst == null || _portal.isShowing || !widget.batteries.powered) {
        return;
      }
      if (data == null || data.length < 36) {
        _drops.reset();
        return;
      }
      final stereo = data.length >= 45;
      final leftP = stereo ? data[41] : 0.0;
      final rightP = stereo ? data[43] : 0.0;
      final driverPressure = math.max(leftP, rightP);
      final pressure = driverPressure > 0
          ? driverPressure
          : WooferResponse.spectrumPressure(data) * .55;
      final strength = _drops.sample(
        _last.inMicroseconds / 1e6,
        pressure,
        stereo ? math.max(data[42], data[44]) : 0,
        level: data.length >= 38 ? math.max(data[36], data[37]) : pressure,
      );
      if (strength > 0) {
        burst.fire(
          strength,
          soft: widget.softImpact,
          stereoBias: rightP - leftP,
        );
      }
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mark?.picture.dispose();
    for (final shader in _cones) {
      shader?.dispose();
    }
    _metal?.dispose();
    _film.dispose();
    _clock.dispose();
    _signal.dispose();
    super.dispose();
  }

  void _act(VoidCallback fn) {
    if (widget.haptics) HapticFeedback.selectionClick();
    setState(fn);
  }

  final _portal = OverlayPortalController();
  final _home = GlobalKey();
  late final _film = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 7900),
  )
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _finish();
    })
    ..addListener(_cues);
  int _cue = 0;
  int? _probe;

  void _begin() {
    if (_portal.isShowing) return;
    _clearImpact();
    if (widget.haptics) HapticFeedback.selectionClick();
    _cue = 0;
    _probe = null;
    _portal.show();
    _film.duration = Duration(milliseconds: widget.reduceMotion ? 3000 : 7900);
    _film.forward(from: 0);
    setState(() {});
  }

  void _cues() {
    if (widget.reduceMotion || !widget.haptics) return;
    const beats = [.74, 1.26, 2.24, 5.91, 6.54, 7.02];
    final seconds = _film.value * _length;
    if (_cue >= beats.length || seconds < beats[_cue]) return;
    // Skip missed detents after a dropped frame instead of playing a backlog.
    final current = beats[_cue];
    while (_cue < beats.length && seconds >= beats[_cue]) {
      _cue++;
    }
    if (seconds - current < .09) {
      if (_cue == beats.length) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }
  }

  void _finish() {
    if (!mounted || !_portal.isShowing) return;
    _film.stop();
    _portal.hide();
    setState(() {
      _probe = null;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_portal.isShowing,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _finish();
        },
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: (_) => Positioned.fill(
            child: _Theatre(
              timeline: _film,
              home: _home,
              reduce: widget.reduceMotion,
              panels: _panels(true),
              signal: _signal,
              probe: _probe,
              onProbe: (i) => _act(() => _probe = _probe == i ? null : i),
              finish: _finish,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              if (widget.desk) {
                return _portal.isShowing
                    ? const SizedBox.expand()
                    : _deskFace(box);
              }
              final w = math.min(490.0, box.maxWidth);
              return SizedBox(
                key: _home,
                width: w,
                height: w * 320 / 360,
                child: _portal.isShowing
                    ? null
                    : FittedBox(
                        child: SizedBox(
                          width: 360,
                          height: 320,
                          child: _stage(
                            _labels(_turntable()),
                          ),
                        ),
                      ),
              );
            },
          ),
        ),
      );

  Widget _turntable() {
    final parts = _panels(false);
    final handle = parts.remove(_Unit.handle)!;
    return _Turntable(
      batteries: widget.batteries,
      toggleBattery: widget.toggleBattery,
      signal: _signal,
      finish: widget.look.finish,
      blackout: widget.lightShow == LightShow.blackout,
      reduced: widget.reduceMotion,
      haptics: widget.haptics,
      lyrics: _lyrics,
      handle: _litPart(_Unit.handle, handle),
      front: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final item in parts.entries)
            Positioned.fromRect(
              rect: item.key.home,
              child: _litPart(item.key, item.value),
            ),
        ],
      ),
    );
  }

  Color get _lamp => switch (widget.lightShow) {
        LightShow.rgb => _sampleJblRgb(
            ((_signal.rgbAngle / (math.pi * 2)) % 1.0 + 1.0) % 1.0,
          ),
        LightShow.neon => const Color(0xffff51c4),
        LightShow.album => widget.albumColor ?? tapeColors[widget.look.rings],
        _ => tapeColors[widget.look.rings],
      };

  Widget _litPart(_Unit unit, Widget child) {
    if (!widget.batteries.powered) return Opacity(opacity: .52, child: child);
    final dark = widget.lightShow == LightShow.blackout;
    if (unit.driver) {
      return RepaintBoundary(
        child: CustomPaint(
          foregroundPainter: _SpeakerLights(
            _signal,
            widget.lightShow,
            _lamp,
            unit == _Unit.left ? 0 : 1,
          ),
          child: dark ? Opacity(opacity: .095, child: child) : child,
        ),
      );
    }
    if (!dark || unit == _Unit.meter || unit == _Unit.rack) return child;
    return Opacity(opacity: _keys.contains(unit) ? .48 : .10, child: child);
  }

  Widget _stage(Widget deck) {
    final burst = widget.explosion;
    if (burst == null || widget.reduceMotion) {
      return deck;
    }
    return AnimatedBuilder(
      animation: burst,
      child: RepaintBoundary(child: deck),
      builder: (_, child) {
        final recoil = burst.recoil;
        final scale = 1 + .014 * recoil;
        return Transform(
          key: const Key('boombox_recoil'),
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, -.0012 * recoil)
            ..translateByDouble(0, -3.4 * recoil, 0, 1)
            ..rotateX(.022 * recoil)
            ..rotateZ(.012 * burst.stereoBias * recoil)
            ..scaleByDouble(scale, scale, 1, 1),
          child: child,
        );
      },
    );
  }

  Map<_Unit, Widget> _panels(bool film) {
    Widget art(_Part part) => RepaintBoundary(
          child:
              CustomPaint(painter: _Hardware(part, grille: widget.look.grille)),
        );
    final tint = widget.lightShow == LightShow.blackout
        ? Colors.black
        : DeckLook.tints[widget.look.finish];
    Widget finish(Widget child) => tint == null
        ? child
        : ColorFiltered(
            colorFilter: ColorFilter.mode(
              tint.withAlpha(
                widget.lightShow == LightShow.blackout ? 241 : 160,
              ),
              BlendMode.srcATop,
            ),
            child: child,
          );
    return {
      if (film) _Unit.board: art(_Part.board),
      _Unit.plate: finish(
        Stack(
          fit: StackFit.expand,
          children: [
            art(_Part.body),
            if (_metal != null)
              // This metal shader is independent of the moving drivers.
              PlayerArtworkBoundary(
                child: CustomPaint(painter: _Plate(_metal!), isComplex: true),
              ),
          ],
        ),
      ),
      _Unit.meter: Stack(
        fit: StackFit.expand,
        children: [
          finish(art(_Part.top)),
          Positioned(
            left: 12,
            top: 9,
            width: 332,
            bottom: 9,
            child: _display(film),
          ),
        ],
      ),
      _Unit.handle: Stack(
        fit: StackFit.expand,
        children: [
          finish(art(_Part.handle)),
          Center(
            child: SizedBox(
              width: 236,
              height: 42,
              child: _hit(
                'inspect',
                'Inspect / disassemble',
                _begin,
                Center(
                  child: Container(
                    width: 205,
                    height: 30,
                    decoration: _bezel(7),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _switchCap(film, _acid, widget.reduceMotion),
                        const SizedBox(width: 9),
                        const Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'INSPECT / DISASSEMBLE',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      _Unit.rack: Stack(
        fit: StackFit.expand,
        children: [
          finish(art(_Part.lower)),
          for (int i = 0; i < 4; i++)
            Positioned(
              left: 9 + i * 68 + (i > 1 ? 66 : 0),
              top: 11,
              width: 66,
              height: 54,
              child: _effect(widget.switches[i], i),
            ),
          Positioned(
            left: 149,
            top: 8,
            width: 58,
            height: 58,
            child: HardwareDial(
              key: const Key('boombox_chassis_volume'),
              label: 'Volume',
              fraction: widget.volume,
              readout: widget.setVolume == null
                  ? 'Direct'
                  : '${(widget.volume * 100).round()}%',
              color: tapeColors[widget.look.rings],
              change: widget.setVolume,
              reduce: widget.reduceMotion,
              haptics: widget.haptics,
              mini: true,
            ),
          ),
          const Positioned(
            left: 149,
            top: 59,
            width: 58,
            height: 13,
            child: Center(
              child: Text(
                'VOL',
                style: TextStyle(fontSize: 8, letterSpacing: 1.4),
              ),
            ),
          ),
        ],
      ),
      for (int i = 0; i < 2; i++)
        (i == 0 ? _Unit.left : _Unit.right): CustomPaint(
          painter: const _DriverRim(),
          child: RepaintBoundary(
            child: CustomPaint(
              key: Key(i == 0 ? 'boombox_driver_left' : 'boombox_driver_right'),
              painter: _Speaker(
                _signal,
                _mark,
                _cones[i],
                i,
                widget.lightShow,
                _lamp,
                film || widget.reduceMotion ? null : widget.explosion,
              ),
            ),
          ),
        ),
      _Unit.tape: _cassette(film),
      _Unit.tray:
          DecoratedBox(decoration: _bezel(5), child: art(_Part.contacts)),
      for (int i = 0; i < 3; i++)
        _keys[i]: TransportKey(
          key: Key('boombox_key_$i'),
          action: widget.actions[i],
          wind: widget.seek == null || i == 1 || widget.position == null
              ? null
              : () {
                  final ms = widget.position!.value.inMilliseconds +
                      (i == 0 ? -5000 : 5000);
                  widget.seek!(
                    Duration(
                      milliseconds: ms.clamp(0, widget.duration.inMilliseconds),
                    ),
                  );
                },
          reduce: widget.reduceMotion,
          haptics: widget.haptics,
          mini: true,
        ),
      _Unit.leftMesh: IgnorePointer(child: art(_Part.grille)),
      _Unit.rightMesh: IgnorePointer(child: art(_Part.grille)),
    };
  }

  Widget _display(bool film) {
    if (!widget.batteries.powered) {
      return const ColoredBox(color: Color(0xff08090a));
    }
    final available = widget.lyrics != null && !film && !widget.desk;
    if (available && _lyrics) {
      return Semantics(
        label: 'Lyrics. Return to ${_modes[_mode]}',
        button: true,
        onTap: _toggleLyrics,
        child: GestureDetector(
          key: const Key('boombox_lyrics'),
          onTap: _toggleLyrics,
          behavior: HitTestBehavior.opaque,
          child: widget.lyrics,
        ),
      );
    }
    final meter = RepaintBoundary(
      child: CustomPaint(painter: _Meter(_signal, _mode, lyrics: available)),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        meter,
        Row(
          children: [
            SizedBox(
              width: available ? 74 : 332,
              child: _hit(
                'meter',
                '${_modes[_mode]}. Change meter',
                () => _act(() => _mode = (_mode + 1) % _modes.length),
                const SizedBox.expand(),
              ),
            ),
            if (available)
              Expanded(
                child: _hit(
                  'visualizer',
                  'Show lyrics',
                  _toggleLyrics,
                  const SizedBox.expand(),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _hit(String id, String label, VoidCallback? tap, Widget child) =>
      Semantics(
        label: label,
        button: true,
        enabled: tap != null,
        excludeSemantics: true,
        onTap: tap,
        child: GestureDetector(
          key: Key('boombox_$id'),
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          child: child,
        ),
      );

  Widget _effect(DeckSwitch sw, int i) {
    final enabled = sw.tap != null;
    final color = const [_fire, _ice, _fire, _acid][i];
    return _hit(
      'switch_$i',
      '${sw.label}, ${sw.active ? 'on' : 'off'}',
      !enabled ? null : () => _act(sw.tap!),
      Opacity(
        opacity: enabled ? 1 : .45,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 22,
              child: Center(
                child: Text(
                  sw.label.replaceFirst(' ', '\n'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    letterSpacing: .42,
                    height: 1.06,
                    fontSize: 8.6,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _switchCap(sw.active, color, widget.reduceMotion),
                const SizedBox(width: 5),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: sw.active ? color : const Color(0xff50484c),
                    boxShadow: sw.active
                        ? [BoxShadow(color: color, blurRadius: 6)]
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cassette(bool film) {
    final turn = !film && widget.seek != null && widget.position != null;
    void eject() => _act(() => _open = !_open);
    return Semantics(
      label: _open ? 'Close cassette' : 'Eject cassette',
      button: true,
      onTap: eject,
      excludeSemantics: true,
      // Let a short turn on a 22px reel win before the surrounding scroll view.
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          gestureSettings: const DeviceGestureSettings(touchSlop: 3),
        ),
        child: GestureDetector(
          key: const Key('boombox_cassette'),
          behavior: HitTestBehavior.opaque,
          onTap: eject,
          onDoubleTap: film ? null : widget.flip,
          child: film
              ? AnimatedBuilder(
                  animation: _film,
                  builder: (_, __) {
                    final t = widget.reduceMotion ? 5.0 : _film.value * _length;
                    final lift = _interval(t, 2.1, 2.66) *
                        (1 - _interval(t, 5.82, 6.33));
                    return _tapeAt(_open ? 1 : lift);
                  },
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    _Motion(
                      widget.sideB ? 1 : 0,
                      widget.reduceMotion,
                      (side) => Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, -.002)
                          ..rotateY(math.pi * (side - side.round())),
                        child: _Motion(
                          _open ? 1 : 0,
                          widget.reduceMotion,
                          _tapeAt,
                          stiffness: 255,
                          damping: 24,
                        ),
                      ),
                      stiffness: 160,
                      damping: 22,
                    ),
                    // Keep the gap between reels free for turning the deck.
                    if (turn)
                      for (final x in [0.0, 60.0])
                        Positioned(
                          left: x,
                          top: 0,
                          bottom: 0,
                          width: 46,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            dragStartBehavior: DragStartBehavior.down,
                            onPanStart: _startScrub,
                            onPanUpdate: _turn,
                            onPanEnd: (_) => _endScrub(),
                            onPanCancel: () => _endScrub(cancel: true),
                          ),
                        ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _tapeAt(double d) {
    final t = d.clamp(0.0, 1.0);
    final tape = widget.tape;
    final tracks = widget.sideB ? tape?.b : tape?.a;
    final elapsed = tracks == null
        ? 0
        : Mixtape.seconds(
            tracks.takeWhile((track) => track.id != widget.trackId),
          );
    final shell =
        tape == null ? const Color(0xff252328) : tapeColors[tape.color];
    final stamp = tape == null
        ? 'BOOMBOX / 01'
        : '${tapeStamps[tape.stamp]}  C${tape.minutes} / ${widget.sideB ? 'B' : 'A'}';
    final scrub = _scrub?.round() ?? 0;
    return DecoratedBox(
      decoration: _bezel(6),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 4,
            right: 4,
            top: 5 - 8 * d,
            height: 65,
            child: Transform(
              transform: Matrix4.identity()
                ..setEntry(3, 2, -.002)
                ..rotateX(-.18 * d),
              alignment: Alignment.bottomCenter,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: shell,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.white38),
                ),
                child: Stack(
                  children: [
                    if (t > .01 || widget.look.door == 2)
                      Positioned(
                        top: 3,
                        left: 3,
                        right: 3,
                        height: 23,
                        child: ColoredBox(
                          color: _ivory,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Text(
                                widget.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: _black,
                                  fontSize: 9,
                                  height: 1.05,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 4,
                      right: 4,
                      top: 28,
                      height: 26,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _Reels(
                            _signal,
                            widget.position,
                            widget.duration,
                            _scrub,
                            elapsed,
                            tracks == null ? 0 : Mixtape.seconds(tracks),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, -.0014)
                ..translateByDouble(0, -2 * math.sin(t * math.pi), 0, 1)
                ..rotateX(-1.29 * d),
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _Hardware(
                    _Part.door,
                    door: widget.look.door,
                    accent: tape == null ? null : shell,
                  ),
                  child: Stack(
                    children: [
                      if (widget.look.door != 2)
                        Positioned(
                          top: 6,
                          left: 22,
                          right: 22,
                          height: 22,
                          child: SvgPicture.asset(
                            'assets/brand/skift_header_white.svg',
                            colorFilter: const ColorFilter.mode(
                              _ivory,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 5,
                        left: 0,
                        right: 0,
                        child: Text(
                          stamp,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 7,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_scrub != null)
            Positioned.fill(
              child: Center(
                child: ColoredBox(
                  color: _black,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Text(
                      '${scrub ~/ 60000}:${(scrub ~/ 1000 % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(color: _acid, fontSize: 14),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Widget _switchCap(bool active, Color color, bool reduce) => Container(
      width: 35,
      height: 17,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: _black,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white24, width: .7),
      ),
      child: _Motion(
        active ? 1 : 0,
        reduce,
        (v) => Align(
          alignment: Alignment(2 * v - 1, 0),
          child: Container(
            width: 16,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xfff6dfc8),
                  Color(0xff91868b),
                  Color(0xff5f5356),
                ],
              ),
            ),
            child: Center(
              child: Container(
                height: 8,
                width: 3,
                color: active ? color : _black,
              ),
            ),
          ),
        ),
      ),
    );

BoxDecoration _bezel(double radius) => BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: const Color(0xff91848a), width: .8),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xff524b50),
          Color(0xff17161c),
          Color(0xff27262d),
          Color(0xff09080c),
        ],
        stops: [
          0,
          .13,
          .9,
          1,
        ],
      ),
      boxShadow: const [
        BoxShadow(color: Colors.black54, blurRadius: 3, offset: Offset(0, 2)),
      ],
    );
