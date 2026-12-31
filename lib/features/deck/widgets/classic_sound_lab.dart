part of '../deck_screen.dart';

class _LabTitle extends StatelessWidget {
  const _LabTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: context.text.titleLarge?.copyWith(
            color: context.tokens.ink,
            fontSize: 22,
            letterSpacing: -.8,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}

class _LabConsole extends StatelessWidget {
  const _LabConsole({
    required this.fx,
    required this.ctrl,
    required this.still,
    required this.openVibes,
    required this.openEq,
  });
  final AudioFxState fx;
  final AudioFxNotifier ctrl;
  final bool still;
  final VoidCallback openVibes, openEq;

  @override
  Widget build(BuildContext context) {
    final duration = still ? Duration.zero : const Duration(milliseconds: 270);
    final tokens = context.tokens;
    final selected = fx.customMode ? 'Custom' : fx.activeMacro.label;
    const cream = Color(0xffffd4ae);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(27),
            gradient: const LinearGradient(
              colors: [Color(0xff372748), Color(0xff241b40)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      toggled: !fx.masterBypass,
                      button: true,
                      child: GestureDetector(
                        key: const Key('lab_master_bypass_button'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => ctrl.toggleMasterBypass(),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: duration,
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: fx.masterBypass ? Colors.white12 : cream,
                              ),
                              child: Icon(
                                Icons.power_settings_new_rounded,
                                size: 21,
                                color: fx.masterBypass
                                    ? Colors.white
                                    : const Color(0xff471d14),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                fx.masterBypass ? 'Bypassed' : 'Engine on',
                                style: context.text.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Container(
                    height: 39,
                    width: 94,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Stack(
                      children: [
                        AnimatedAlign(
                          alignment: fx.isSlotB
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          duration: duration,
                          curve: Curves.easeOutCubic,
                          child: Container(
                            width: 44,
                            decoration: BoxDecoration(
                              color: const Color(0xffdacbff),
                              borderRadius: BorderRadius.circular(22),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (final b in [false, true])
                              Expanded(
                                child: Semantics(
                                  selected: b == fx.isSlotB,
                                  button: true,
                                  label: b ? 'Slot B' : 'Slot A',
                                  child: GestureDetector(
                                    key: b == fx.isSlotB
                                        ? null
                                        : const Key('lab_ab_compare_button'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: b == fx.isSlotB
                                        ? null
                                        : ctrl.toggleAbSlot,
                                    child: Center(
                                      child: Text(
                                        b ? 'B' : 'A',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: b == fx.isSlotB
                                              ? const Color(0xff2d1e40)
                                              : Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Expanded(
                    flex: 53,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          key: const Key('lab_vibe_preset_row'),
                          onTap: openVibes,
                          behavior: HitTestBehavior.opaque,
                          child: Row(
                            children: [
                              Flexible(
                                child: AnimatedSwitcher(
                                  duration: duration,
                                  child: Text(
                                    selected,
                                    key: ValueKey(selected),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        context.text.headlineMedium?.copyWith(
                                      color: Colors.white,
                                      height: 1.02,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -1,
                                      fontSize: selected.length > 10 ? 21 : 29,
                                    ),
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.expand_more_rounded,
                                color: Colors.white70,
                                size: 21,
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          key: const Key('lab_eq_preset_row'),
                          onTap: openEq,
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.equalizer_rounded,
                                  color: Color(0xffacdfff),
                                  size: 18,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'EQ · ${fx.activeEqPresetLabel}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xffc6eaff),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: Color(0xffacdfff),
                                  size: 17,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 47,
                    child: RepaintBoundary(
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(
                          (fx.activeMacro, fx.isSlotB, fx.masterBypass),
                        ),
                        tween: Tween(begin: still ? 1 : 0, end: 1),
                        duration: still
                            ? Duration.zero
                            : const Duration(milliseconds: 1050),
                        builder: (_, t, __) => SizedBox(
                          height: 82,
                          child: CustomPaint(painter: _LabWave(fx, t)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: SkiftScrollPhysics.horizontal,
          child: Row(
            children: [
              for (final macro in VibeMacro.values)
                Builder(
                  builder: (ctx) {
                    final active = !fx.customMode && fx.activeMacro == macro;
                    return Semantics(
                      selected: active,
                      button: true,
                      child: GestureDetector(
                        key: ValueKey('lab_macro_${macro.id}'),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ctrl.selectMacro(macro);
                          Scrollable.of(ctx).position.ensureVisible(
                                ctx.findRenderObject()!,
                                alignment: .5,
                                duration: duration,
                                curve: Curves.easeOutCubic,
                              );
                        },
                        child: AnimatedContainer(
                          duration: duration,
                          margin: const EdgeInsets.only(right: 7),
                          padding: const EdgeInsets.fromLTRB(8, 7, 14, 7),
                          decoration: BoxDecoration(
                            color: active ? macro.accentColor : tokens.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: active
                                  ? Colors.transparent
                                  : tokens.border.withAlpha(110),
                            ),
                          ),
                          child: Row(
                            children: [
                              AnimatedRotation(
                                turns: active ? 0 : -.04,
                                duration: duration,
                                child: Container(
                                  width: 30,
                                  height: 30,
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: active
                                        ? Colors.black.withAlpha(145)
                                        : const Color(0xff36294a),
                                  ),
                                  child: SvgPicture.asset(
                                    macro.svgAsset,
                                    colorFilter: ColorFilter.mode(
                                      active ? Colors.white : macro.accentColor,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                macro.label,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: active
                                      ? const Color(0xff271834)
                                      : tokens.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// Decorative response to the mix settings, independent of playback telemetry.
class _LabWave extends CustomPainter {
  const _LabWave(this.fx, this.t);
  final AudioFxState fx;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint()..strokeCap = StrokeCap.round;
    const count = 26;
    final step = size.width / count;
    final gains = fx.eqPreviewGains10;
    final phase =
        fx.pitchSemitones * .16 + fx.speed + math.sin(t * math.pi) * 2.4;
    final shader = const LinearGradient(
      colors: [
        Color(0xffffaf64),
        Color(0xffff8b9b),
        Color(0xffca9dff),
        Color(0xff89ceff),
        Color(0xff7febcb),
      ],
    ).createShader(bounds);
    for (int i = 0; i < count; i++) {
      final x = (i + .5) * step;
      final u = i / (count - 1);
      final boost = (fx.bassGainDb * (1 - u) + fx.trebleGainDb * u) / 15;
      final level = .43 +
          .18 * math.sin(13 * u + phase) +
          .16 * math.sin(25 * u - phase) +
          .2 * fx.reverbWet +
          .3 * boost +
          gains[(u * (gains.length - 1)).round()] / 45;
      final height = fx.masterBypass
          ? 0.0
          : level.clamp(.07, 1.0) *
              math.pow(math.sin(math.pi * u).abs(), .48) *
              size.height *
              .45 *
              Curves.easeOutBack.transform(t);
      final y = size.height / 2 +
          math.sin(11 * u + phase) *
              size.height *
              .09 *
              (fx.masterBypass ? 0 : 1);
      paint
        ..shader = shader
        ..strokeWidth = math.min(6, step * .69);
      canvas.drawLine(Offset(x, y - height), Offset(x, y + height), paint);
    }
  }

  @override
  bool shouldRepaint(_LabWave old) => old.fx != fx || old.t != t;
}

class _LabDials extends StatelessWidget {
  const _LabDials({
    required this.fx,
    required this.ctrl,
    required this.still,
    required this.formatDb,
  });
  final AudioFxState fx;
  final AudioFxNotifier ctrl;
  final bool still;
  final String Function(double) formatDb;
  @override
  Widget build(BuildContext context) {
    final controls = <(
      String,
      String Function(double),
      double,
      double,
      double,
      double,
      Color,
      Color,
      ValueChanged<double>
    )>[
      (
        'Bass',
        formatDb,
        fx.bassGainDb,
        0,
        15,
        0.1,
        const Color(0xffffd2ad),
        const Color(0xff963612),
        ctrl.setBassGainDb
      ),
      (
        'Treble',
        formatDb,
        fx.trebleGainDb,
        0,
        15,
        0.1,
        const Color(0xffd8ccff),
        const Color(0xff52329f),
        ctrl.setTrebleGainDb
      ),
      (
        'Reverb',
        (v) => '${(v * 100).round()}%',
        fx.reverbWet,
        0,
        1,
        0.01,
        const Color(0xffb5ecda),
        const Color(0xff006659),
        ctrl.setReverbWet
      ),
      (
        'Pitch',
        (v) => '${v > 0 ? "+" : ""}${v.toStringAsFixed(1)} st',
        fx.pitchSemitones,
        -12,
        12,
        0.5,
        const Color(0xffffc7d6),
        const Color(0xffa01e51),
        ctrl.setPitchSemitones
      ),
    ];
    return LayoutBuilder(
      key: const Key('lab_vst_knob_deck'),
      builder: (context, c) {
        final cols = c.maxWidth > 640
            ? 4
            : c.maxWidth < 270 ||
                    MediaQuery.textScalerOf(context).scale(14) > 21
                ? 1
                : 2;
        final width = (c.maxWidth - (cols - 1) * 9) / cols;
        return Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            for (final (
                  i,
                  (label, formatText, value, min, max, step, fill, ink,
                      onChanged)
                ) in controls.indexed)
              SizedBox(
                width: width,
                child: _LabAngularDial(
                  key: Key('vst_knob_${label.toLowerCase()}'),
                  label: label,
                  formatText: formatText,
                  value: value,
                  min: min,
                  max: max,
                  step: step,
                  defaultValue: 0,
                  fill: fill,
                  ink: ink,
                  width: width,
                  still: still,
                  locked: i < 2 && fx.boomBoxBassPlus,
                  onChanged: onChanged,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Smooth Classic Quick Controls rotary dial powered by the same hold-to-focus
/// [RotaryDialAngularTracker] circular arc logic used by Equalizer's Bass &
/// Treble knobs so dragging never backfires or reverses.
class _LabAngularDial extends StatefulWidget {
  const _LabAngularDial({
    super.key,
    required this.label,
    required this.formatText,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.defaultValue,
    required this.fill,
    required this.ink,
    required this.width,
    required this.still,
    required this.locked,
    required this.onChanged,
  });

  final String label;
  final String Function(double) formatText;
  final double value;
  final double min;
  final double max;
  final double step;
  final double defaultValue;
  final Color fill;
  final Color ink;
  final double width;
  final bool still;
  final bool locked;
  final ValueChanged<double> onChanged;

  @override
  State<_LabAngularDial> createState() => _LabAngularDialState();
}

class _LabAngularDialState extends State<_LabAngularDial> {
  static const Duration _holdFocusDelay = Duration(milliseconds: 140);

  final GlobalKey _dialKey = GlobalKey();
  late final RotaryDialAngularTracker _tracker = RotaryDialAngularTracker(
    initialNormalized: _toNormalized(widget.value),
  );

  double _activeVal = 0.0;
  double _lastEmittedVal = 0.0;
  bool _dragging = false;
  StudioScrollLockController? _heldScrollLock;

  double get _span => widget.max - widget.min;

  double _toNormalized(double v) {
    if (_span <= 0.0) return 0.0;
    return ((v - widget.min) / _span).clamp(0.0, 1.0);
  }

  double _fromNormalized(double norm) =>
      (widget.min + norm.clamp(0.0, 1.0) * _span)
          .clamp(widget.min, widget.max);

  double _quantize(double v) {
    if (widget.step <= 0.0) return v.clamp(widget.min, widget.max);
    final snapped = (v / widget.step).round() * widget.step;
    return double.parse(snapped.toStringAsFixed(4))
        .clamp(widget.min, widget.max);
  }

  (Offset, double)? _dialGeometry() {
    final box = _dialKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    final radius = math.min(box.size.width, box.size.height) * 0.5;
    return (center, radius);
  }

  void _lockScroll() {
    if (_heldScrollLock != null) return;
    final lock = StudioScrollLockScope.maybeOf(context);
    if (lock != null) {
      lock.acquire();
      _heldScrollLock = lock;
    }
  }

  void _unlockScroll() {
    _heldScrollLock?.release();
    _heldScrollLock = null;
  }

  void _startHold(Offset globalPosition) {
    if (widget.locked) return;
    _lockScroll();
    _activeVal = widget.value;
    _lastEmittedVal = _quantize(_activeVal);
    final geom = _dialGeometry();
    if (geom != null) {
      _tracker.begin(
        initialNormalized: _toNormalized(_activeVal),
        center: geom.$1,
        position: globalPosition,
        radius: geom.$2,
      );
    }
    HapticFeedback.selectionClick();
    setState(() => _dragging = true);
  }

  void _updateHold(Offset globalPosition) {
    if (!_dragging || widget.locked) return;
    final geom = _dialGeometry();
    if (geom == null) return;
    final nextNorm = _tracker.update(
      center: geom.$1,
      position: globalPosition,
      radius: geom.$2,
    );
    if (nextNorm == null) return;

    final next = _fromNormalized(nextNorm);
    if (next == _activeVal) return;

    // Keep smooth sub-step needle tracking while emitting clean audio steps.
    setState(() => _activeVal = next);
    final stepped = _quantize(next);
    if (stepped == _lastEmittedVal) return;
    if (stepped == widget.min || stepped == widget.max) {
      HapticFeedback.selectionClick();
    }
    _lastEmittedVal = stepped;
    widget.onChanged(stepped);
  }

  void _endDrag() {
    _tracker.end();
    _unlockScroll();
    if (_dragging) {
      setState(() => _dragging = false);
    }
  }

  void _openNumericInput() {
    if (widget.locked) return;
    HapticFeedback.selectionClick();
    showStudioParamInputDialog(
      context: context,
      label: widget.label,
      valueText: widget.formatText(widget.value),
      value: widget.value,
      min: widget.min,
      max: widget.max,
      defaultValue: widget.defaultValue,
      accent: widget.ink,
      onChanged: (v) => widget.onChanged(_quantize(v)),
    );
  }

  @override
  void dispose() {
    _unlockScroll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final liveVal = _dragging ? _activeVal : widget.value;
    final displayVal = _dragging ? _quantize(_activeVal) : widget.value;
    final norm = _toNormalized(liveVal);
    final zero = _toNormalized(widget.defaultValue);
    final text = widget.formatText(displayVal);
    final dialSize = widget.width < 155 ? 46.0 : 54.0;

    final face = Semantics(
      label: widget.label,
      value: widget.locked ? 'Controlled by Bass Plus' : text,
      enabled: !widget.locked,
      child: AnimatedContainer(
        duration: widget.still
            ? Duration.zero
            : const Duration(milliseconds: 140),
        padding: EdgeInsets.symmetric(
          horizontal: widget.width < 155 ? 9 : 12,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          color: widget.locked
              ? widget.fill.withAlpha(145)
              : _dragging
                  ? Color.lerp(widget.fill, Colors.white, .27)
                  : widget.fill,
        ),
        child: Row(
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(
                begin: widget.still ? norm : zero,
                end: norm,
              ),
              duration: widget.still || _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              builder: (context, n, _) => AnimatedScale(
                scale: _dragging ? 1.06 : 1.0,
                duration: widget.still
                    ? Duration.zero
                    : const Duration(milliseconds: 110),
                curve: Curves.easeOutCubic,
                child: SizedBox.square(
                  key: _dialKey,
                  dimension: dialSize,
                  child: CustomPaint(
                    painter: _LabDialPainter(
                      n,
                      zero,
                      widget.ink,
                      _dragging,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.45,
                        color: Color.lerp(widget.ink, Colors.black, .55),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.locked ? 'Bass Plus' : text,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: widget.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (widget.locked) {
      return IgnorePointer(child: face);
    }

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          () => TapGestureRecognizer(debugOwner: this),
          (tap) {
            tap.onTap = _openNumericInput;
          },
        ),
        DoubleTapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
          () => DoubleTapGestureRecognizer(debugOwner: this),
          (tap) {
            tap.onDoubleTap = () {
              HapticFeedback.mediumImpact();
              widget.onChanged(widget.defaultValue);
            };
          },
        ),
        // Hold-to-focus (140 ms) locks page scrolling and tracks circular arcs
        // around the dial center, matching Equalizer's Bass & Treble knobs.
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            duration: _holdFocusDelay,
            debugOwner: this,
          ),
          (lp) {
            lp.onLongPressStart = (d) => _startHold(d.globalPosition);
            lp.onLongPressMoveUpdate = (d) => _updateHold(d.globalPosition);
            lp.onLongPressEnd = (_) => _endDrag();
            lp.onLongPressCancel = _endDrag;
          },
        ),
      },
      child: face,
    );
  }
}

class _LabDialPainter extends CustomPainter {
  const _LabDialPainter(this.value, this.zero, this.ink, this.dragging);
  final double value, zero;
  final Color ink;
  final bool dragging;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    canvas.translate(r, r);
    const start = math.pi * .75, span = math.pi * 1.5;
    final ring = Rect.fromCircle(center: Offset.zero, radius: r - 2);
    final p = Paint()
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..color = ink.withAlpha(55);
    canvas.drawArc(ring, start, span, false, p);
    canvas.drawArc(
      ring,
      start + span * zero,
      span * (value - zero),
      false,
      p..color = ink,
    );
    final radius = r * (dragging ? .76 : .70);
    canvas.drawCircle(Offset.zero, radius, p..style = PaintingStyle.fill);
    canvas.rotate(start + span * value);
    canvas.drawLine(
      Offset(radius * .37, 0),
      Offset(radius * .77, 0),
      p
        ..color = Colors.white
        ..strokeWidth = 3,
    );
    canvas.drawCircle(Offset(r - 2, 0), 2.5, p..color = ink);
  }

  @override
  bool shouldRepaint(_LabDialPainter old) =>
      old.value != value ||
      old.zero != zero ||
      old.ink != ink ||
      old.dragging != dragging;
}

class _LabTools extends StatelessWidget {
  const _LabTools({
    required this.still,
    required this.active,
    required this.status,
    required this.open,
  });
  final bool still;
  final bool Function(_SoundLabSection) active;
  final String Function(_SoundLabSection) status;
  final ValueChanged<_SoundLabSection> open;
  @override
  Widget build(BuildContext context) {
    const order = [
      _SoundLabSection.equalizer,
      _SoundLabSection.tempo,
      _SoundLabSection.systemEq,
      _SoundLabSection.pitch,
      _SoundLabSection.reverb,
      _SoundLabSection.delay,
      _SoundLabSection.stutter,
      _SoundLabSection.drive,
      _SoundLabSection.tone,
      _SoundLabSection.compressor,
      _SoundLabSection.spatial,
      _SoundLabSection.autoeq,
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 630
            ? 3
            : c.maxWidth < 270 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19
                ? 1
                : 2;
        return Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            for (final s in order)
              SizedBox(
                width: (c.maxWidth - 9 * (cols - 1)) / cols,
                child: _LabTool(
                  section: s,
                  active: active(s),
                  status: status(s),
                  still: still,
                  open: () => open(s),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _LabTool extends StatefulWidget {
  const _LabTool({
    required this.section,
    required this.active,
    required this.status,
    required this.still,
    required this.open,
  });
  final _SoundLabSection section;
  final bool active, still;
  final String status;
  final VoidCallback open;
  @override
  State<_LabTool> createState() => _LabToolState();
}

class _LabToolState extends State<_LabTool> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final s = widget.section;
    final details = expanded
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              s.subtitle,
              style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
            ),
          )
        : const SizedBox.shrink();
    final tint = s.tint;
    final ink = Color.lerp(tint, Colors.black, .68)!;
    final duration =
        widget.still ? Duration.zero : const Duration(milliseconds: 240);
    return Material(
      color: widget.active
          ? Color.alphaBlend(tint.withAlpha(37), tokens.surface)
          : tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color:
              widget.active ? tint.withAlpha(170) : tokens.border.withAlpha(90),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('sound_lab_tool_${s.id}'),
        onTap: widget.open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 5, 9, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TweenAnimationBuilder<double>(
                    key: ValueKey((expanded, widget.active)),
                    tween: Tween(begin: widget.still ? 1 : 0, end: 1),
                    duration: widget.still
                        ? Duration.zero
                        : Duration(milliseconds: 700 + 30 * s.index),
                    builder: (_, t, child) => Transform.rotate(
                      angle: math.sin(t * math.pi * 3) * (1 - t) * .55,
                      child: Transform.scale(
                        scale: .72 + .28 * Curves.easeOutBack.transform(t),
                        child: Container(
                          width: 35,
                          height: 35,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tint,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: switch (s) {
                            _SoundLabSection.tempo ||
                            _SoundLabSection.reverb ||
                            _SoundLabSection.equalizer =>
                              CustomPaint(
                                size: const Size.square(24),
                                painter: _ToolMotion(s, ink, t),
                              ),
                            _ => child,
                          },
                        ),
                      ),
                    ),
                    child: StudioModuleSvgIcon(
                      s.glyph,
                      color: ink,
                      size: 23,
                    ),
                  ),
                  const Spacer(),
                  if (widget.active)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? tint
                          : ink,
                    ),
                  IconButton(
                    tooltip: expanded ? 'Hide details' : 'About ${s.title}',
                    onPressed: () => setState(() => expanded = !expanded),
                    icon: AnimatedRotation(
                      turns: expanded ? .5 : 0,
                      duration: duration,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: tokens.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  s.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.45,
                    color: tokens.ink,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                widget.status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: tokens.inkMuted,
                ),
              ),
              if (widget.still)
                details
              else
                AnimatedSize(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topLeft,
                  child: details,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolMotion extends CustomPainter {
  const _ToolMotion(this.section, this.ink, this.t);
  final _SoundLabSection section;
  final Color ink;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = ink
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (section == _SoundLabSection.tempo) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(2, 5, 20, 14),
          const Radius.circular(3),
        ),
        pen,
      );
      for (final x in [8.0, 16.0]) {
        final center = Offset(x, 11.5);
        canvas.drawCircle(center, 3.1, pen);
        canvas.drawLine(
          center,
          center + Offset.fromDirection(t * math.pi * 3, 1.7),
          pen,
        );
      }
      canvas.drawLine(const Offset(8, 16.8), const Offset(16, 16.8), pen);
    } else if (section == _SoundLabSection.reverb) {
      const source = Offset(6, 12);
      canvas.drawCircle(source, 2.4, pen);
      for (var i = 0; i < 3; i++) {
        final phase = (i + t * 3) / 3 % 1;
        canvas.drawArc(
          Rect.fromCircle(center: source, radius: 6 + phase * 12),
          -.65,
          1.3,
          false,
          pen..color = ink.withValues(alpha: 1 - phase),
        );
      }
    } else {
      for (var i = 0; i < 3; i++) {
        final x = 5 + i * 7.0;
        final y = 12 + 4 * math.cos(t * math.pi * 4 + i * 2.4);
        canvas.drawLine(
          Offset(x, 4),
          Offset(x, 20),
          pen..style = PaintingStyle.stroke,
        );
        canvas.drawCircle(Offset(x, y), 2.65, pen..style = PaintingStyle.fill);
      }
    }
  }

  @override
  bool shouldRepaint(_ToolMotion old) =>
      old.t != t || old.ink != ink || old.section != section;
}
