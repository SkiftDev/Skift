import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/skift_eq_codec.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import 'sound_lab_minimal_widgets.dart';
import 'studio_fx_controls.dart';

const _mint = Color(0xFF68F5CC);
const _muted = Color(0xFFABB1BE);
const _panel = Color(0xFF15181F);
const _spectrum = [
  Color(0xFFCBFA64),
  Color(0xFF5EF898),
  _mint,
  Color(0xFF5ACFFF),
  Color(0xFFA69AFF),
];

String _db(double value) =>
    '${value >= 0.05 ? '+' : ''}${value.abs() < .05 ? '0.0' : value.toStringAsFixed(1)}';

String _frequency(String label) => label.toLowerCase().endsWith('k')
    ? '${label.substring(0, label.length - 1)} kHz'
    : '$label Hz';

class _Lane {
  const _Lane(
    this.id,
    this.label,
    this.title,
    this.color,
    this.value,
    this.change, {
    this.min = -15,
    this.max = 15,
    this.lock,
    this.unlock,
  });

  final String id, label, title;
  final Color color;
  final double value, min, max;
  final ValueChanged<double> change;
  final String? lock;
  final VoidCallback? unlock;

  double step(double delta) =>
      ((value + delta) * 10).round().clamp(min * 10, max * 10) / 10;

  void edit(BuildContext context) {
    showStudioParamInputDialog(
      context: context,
      label: title,
      valueText: '${_db(value)} dB',
      value: value,
      min: min,
      max: max,
      defaultValue: 0,
      step: .1,
      accent: color,
      onChanged: change,
    );
  }
}

class FullscreenEq extends ConsumerStatefulWidget {
  const FullscreenEq({
    required this.onPresets,
    required this.onSave,
    super.key,
  });
  final VoidCallback onPresets, onSave;

  @override
  ConsumerState<FullscreenEq> createState() => _FullscreenEqState();
}

class _FullscreenEqState extends ConsumerState<FullscreenEq> {
  bool _fine = false;
  bool _wide = false;
  bool _tone = false;
  // Preamp is always pinned at index -1. Keep the last band in view when
  // selecting it, including across rotation and changes of lane width.
  int _band = 0;
  bool _preamp = false;

  void _select(int index) {
    if (_preamp == (index < 0) && (index < 0 || _band == index)) return;
    setState(() {
      _preamp = index < 0;
      if (index >= 0) _band = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Gain changes are observed only by the affected lane and readout.
    ref.watch(
      audioFxProvider.select(
        (fx) => (
          fx.eqMode,
          fx.graphicBandCount,
          fx.lab,
          fx.parametricBands.length,
          fx.masterBypass,
          fx.eqEnabled,
          fx.toneEnabled,
          fx.activeEqPresetLabel,
        ),
      ),
    );
    final fx = ref.read(audioFxProvider);
    final ctrl = ref.read(audioFxProvider.notifier);
    final peq = fx.eqMode == EqMode.parametric;
    final centers = fx.graphicCenters;
    final count = _tone
        ? 2
        : peq
            ? fx.parametricBands.length
            : centers.length;
    final current = math.min(_band, count - 1);
    final selected = _preamp ? -1 : current;
    final enabled = _tone ? fx.toneEnabled : fx.eqEnabled;
    final active = !fx.masterBypass && enabled;

    _Lane lane(WidgetRef ref, int i) {
      if (i < 0) {
        final (gain, auto) = ref
            .watch(audioFxProvider.select((s) => (s.preampDb, s.autoPreamp)));
        return _Lane(
          'preamp',
          'Preamp',
          'Preamp',
          const Color(0xFFE5E9F4),
          gain,
          ctrl.setPreampDb,
          min: -24,
          max: 24,
          lock: auto ? 'AUTO' : null,
          unlock: auto ? () => ctrl.setAutoPreamp(false) : null,
        );
      }
      if (_tone) {
        final bass = i == 0;
        final gain = ref.watch(
          audioFxProvider.select((s) => bass ? s.bassGainDb : s.trebleGainDb),
        );
        final name = bass ? 'Bass' : 'Treble';
        return _Lane(
          name,
          name,
          name,
          bass ? _spectrum[1] : _spectrum[3],
          gain,
          (v) {
            if (!ref.read(audioFxProvider).toneEnabled && v > 0) {
              ctrl.setToneEnabled(true);
            }
            bass ? ctrl.setBassGainDb(v) : ctrl.setTrebleGainDb(v);
          },
          min: 0,
        );
      }
      final position = i * (_spectrum.length - 1) / math.max(count - 1, 1);
      final color = Color.lerp(
        _spectrum[position.floor()],
        _spectrum[position.ceil()],
        position % 1,
      )!;
      if (peq) {
        final b = ref.watch(
          audioFxProvider.select((s) => s.parametricBands.elementAtOrNull(i)),
        );
        if (b != null) {
          final label = GraphicEqLayouts.formatFreqLabel(b.freqHz);
          return _Lane(
            b.id,
            label,
            '${_frequency(label)} · ${b.type.apoCode} ${b.channel.shortLabel}',
            color,
            b.type.usesGain ? b.gainDb : 0,
            (v) => ctrl.updateParametricBand(b.id, b.copyWith(gainDb: v)),
            min: -36,
            max: 36,
            lock: !b.enabled
                ? 'OFF'
                : !b.type.usesGain
                    ? b.type.apoCode
                    : null,
            unlock: !b.enabled
                ? () =>
                    ctrl.updateParametricBand(b.id, b.copyWith(enabled: true))
                : null,
          );
        }
      }
      final gain = ref.watch(
        audioFxProvider
            .select((s) => s.activeGraphicGains.elementAtOrNull(i) ?? 0.0),
      );
      final label = count == 10 && !fx.lab.graphicCustom
          ? SoundLabMinimalEqFaderBank.shortFreqLabels[i]
          : GraphicEqLayouts.formatFreqLabel(centers[i]);
      return _Lane(
        'graphic_$i',
        label,
        _frequency(label),
        color,
        gain,
        (v) => ctrl.setGraphicBand(i, v),
      );
    }

    Widget strip(int i) => Consumer(
          key: ValueKey((_tone, peq, i)),
          builder: (context, ref, _) {
            final channel = lane(ref, i);
            return _Fader(
              key: Key('eq_full_${channel.id}'),
              lane: channel,
              selected: selected == i,
              fine: _fine,
              select: () => _select(i),
            );
          },
        );

    return Theme(
      data: Theme.of(context).copyWith(
        iconTheme: const IconThemeData(color: Colors.white),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(foregroundColor: Colors.white),
        ),
      ),
      child: Scaffold(
        key: const Key('eq_fullscreen'),
        resizeToAvoidBottomInset: false,
        backgroundColor: const Color(0xFF080A0E),
        body: SafeArea(
          child: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: 'Urbanist',
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final compact = box.maxHeight < 460;
                final width = box.maxWidth;
                final padding = width > 600 ? 20.0 : 8.0;
                final preampWidth = width > 600 ? 70.0 : 50.0;
                final space = width - padding * 2 - preampWidth - 4;
                final capacity =
                    math.max(1, (space / (_wide ? 54 : 29)).floor());
                // Balance the last page instead of stretching a lone band.
                final pages = math.max(1, (count / capacity).ceil());
                final perPage = math.max(1, (count / pages).ceil());
                final start = math.max(0, current ~/ perPage * perPage);
                final end = math.min(count, start + perPage);

                final controls = Row(
                  children: [
                    if (pages > 1)
                      IconButton(
                        key: const Key('eq_full_previous'),
                        tooltip: 'Previous bands',
                        onPressed:
                            start == 0 ? null : () => _select(start - perPage),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _tone
                              ? 'Bass & Treble'
                              : pages > 1
                                  ? '${start + 1}–$end / $count'
                                  : peq
                                      ? 'PEQ · $count'
                                      : '$count bands',
                          style: const TextStyle(color: _muted),
                        ),
                      ),
                    ),
                    if (pages > 1)
                      IconButton(
                        key: const Key('eq_full_next'),
                        tooltip: 'Next bands',
                        onPressed: end == count ? null : () => _select(end),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    const SizedBox(width: 6),
                    _ModeButton(
                      key: const Key('eq_full_tone'),
                      narrow: pages > 1,
                      active: _tone,
                      text: _tone ? 'Bands' : 'Tone',
                      icon:
                          _tone ? Icons.equalizer_rounded : Icons.tune_rounded,
                      tooltip: _tone ? 'Show EQ bands' : 'Show bass and treble',
                      onTap: () => setState(() {
                        _tone = !_tone;
                        _band = 0;
                        _preamp = false;
                      }),
                    ),
                    const SizedBox(width: 6),
                    _ModeButton(
                      key: const Key('eq_full_fine'),
                      narrow: pages > 1,
                      active: _fine,
                      icon: Icons.center_focus_strong_rounded,
                      text: 'Fine',
                      tooltip: 'Fine tuning · ¼ speed',
                      onTap: () => setState(() => _fine = !_fine),
                    ),
                    if (!_tone && count > space ~/ 54)
                      IconButton(
                        key: const Key('eq_full_zoom'),
                        tooltip: _wide ? 'Fit more bands' : 'Widen faders',
                        onPressed: () => setState(() => _wide = !_wide),
                        icon: Icon(
                          _wide
                              ? Icons.zoom_out_rounded
                              : Icons.zoom_in_rounded,
                        ),
                      ),
                  ],
                );

                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: padding),
                  child: Column(
                    children: [
                      SizedBox(
                        height: compact ? 48 : 64,
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                key: const Key('eq_full_presets'),
                                onTap: widget.onPresets,
                                child: Row(
                                  children: [
                                    const SizedBox(width: 6),
                                    if (width > 320) ...[
                                      const Icon(
                                        Icons.graphic_eq_rounded,
                                        color: _mint,
                                        size: 30,
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              'SKIFT EQ',
                                              style: TextStyle(
                                                fontSize: 15,
                                                letterSpacing: 1.6,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  fx.activeEqPresetLabel,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: _muted,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              const Icon(
                                                Icons.expand_more_rounded,
                                                size: 16,
                                                color: _muted,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (compact && width >= 600)
                              SizedBox(
                                width: math.min(width - 275, 390),
                                child: controls,
                              ),
                            IconButton(
                              tooltip: 'Save preset',
                              onPressed: widget.onSave,
                              icon: const Icon(Icons.bookmark_add_outlined),
                            ),
                            IconButton(
                              key: const Key('eq_full_power'),
                              tooltip: fx.boomBoxBassPlus
                                  ? 'Locked by BoomBox Bass+'
                                  : fx.masterBypass
                                      ? 'Enable DSP'
                                      : '${_tone ? 'Tone' : 'EQ bands'} ${active ? 'on' : 'off'}',
                              onPressed: fx.boomBoxBassPlus
                                  ? null
                                  : () {
                                      if (fx.masterBypass) {
                                        ctrl.toggleMasterBypass(false);
                                      }
                                      if (_tone) {
                                        ctrl.setToneEnabled(!active);
                                      } else {
                                        ctrl.setEqEnabled(!active);
                                      }
                                    },
                              icon: Icon(
                                Icons.power_settings_new_rounded,
                                color: active ? _mint : _muted,
                              ),
                            ),
                            IconButton(
                              key: const Key('eq_full_exit'),
                              tooltip: 'Exit full screen',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.fullscreen_exit_rounded),
                            ),
                          ],
                        ),
                      ),
                      if (fx.boomBoxBassPlus)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Container(
                            key: const Key('eq_full_boombox_bass_plus_lock'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xffff8249).withAlpha(36),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xffff8249).withAlpha(140),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_rounded,
                                  size: 14,
                                  color: Color(0xffff8249),
                                ),
                                SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'EQ, Bass & Treble locked by BoomBox Bass+ — turn it off in BoomBox Mode to edit',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (!compact || width < 600)
                        SizedBox(height: 46, child: controls),
                      SizedBox(height: compact ? 2 : 14),
                      Expanded(
                        child: IgnorePointer(
                          ignoring: fx.boomBoxBassPlus,
                          child: Opacity(
                            opacity: fx.boomBoxBassPlus ? 0.38 : 1.0,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(width: preampWidth, child: strip(-1)),
                                const SizedBox(width: 4),
                                if (count == 0)
                                  const Expanded(
                                    child: Center(
                                      child: Text(
                                        'No parametric bands',
                                        style: TextStyle(color: _muted),
                                      ),
                                    ),
                                  ),
                                for (var i = start; i < end; i++)
                                  Expanded(child: strip(i)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: compact ? 4 : 16),
                      Consumer(
                        builder: (context, ref, _) => _Readout(
                          lane: lane(ref, selected),
                          compact: compact,
                        ),
                      ),
                      SizedBox(height: compact ? 2 : 10),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.text,
    required this.narrow,
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onTap,
    super.key,
  });
  final String text, tooltip;
  final IconData icon;
  final bool active, narrow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? _mint : Colors.white;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: active,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 38,
            width: narrow ? 54 : 82,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: active ? _mint.withAlpha(26) : _panel,
              borderRadius: BorderRadius.circular(26),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!narrow) ...[
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 6),
                  ],
                  Text(text, style: TextStyle(color: color, fontSize: 13)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({required this.lane, required this.compact});
  final _Lane lane;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final editable = lane.lock == null;
    final value = '${_db(lane.value)} dB';
    return Container(
      height: compact ? 50 : 78,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: lane.color.withAlpha(40)),
      ),
      child: Row(
        children: [
          if (editable)
            IconButton(
              key: const Key('eq_full_minus'),
              tooltip: 'Decrease 0.1 dB',
              onPressed: lane.value <= lane.min
                  ? null
                  : () => lane.change(lane.step(-.1)),
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
          Expanded(
            child: GestureDetector(
              key: const Key('eq_full_value'),
              behavior: HitTestBehavior.opaque,
              onTap: editable ? () => lane.edit(context) : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      lane.title,
                      style: const TextStyle(fontSize: 13, color: _muted),
                    ),
                    Text(
                      editable
                          ? value
                          : lane.unlock == null
                              ? 'No gain control'
                              : lane.lock!,
                      style: TextStyle(
                        color: lane.color,
                        fontSize: compact ? 18 : 25,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (editable) ...[
            IconButton(
              key: const Key('eq_full_plus'),
              tooltip: 'Increase 0.1 dB',
              onPressed: lane.value >= lane.max
                  ? null
                  : () => lane.change(lane.step(.1)),
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
            const SizedBox(
              height: 22,
              child: VerticalDivider(color: Colors.white24),
            ),
            IconButton(
              tooltip: 'Reset ${lane.title}',
              onPressed: () => lane.change(0),
              icon: const Icon(Icons.restart_alt_rounded),
            ),
          ] else if (lane.unlock != null)
            TextButton(
              onPressed: lane.unlock,
              style: TextButton.styleFrom(foregroundColor: _mint),
              child: Text(lane.lock == 'AUTO' ? 'Use manual' : 'Enable band'),
            ),
        ],
      ),
    );
  }
}

class _Fader extends StatefulWidget {
  const _Fader({
    required this.lane,
    required this.selected,
    required this.fine,
    required this.select,
    super.key,
  });
  final _Lane lane;
  final bool selected, fine;
  final VoidCallback select;

  @override
  State<_Fader> createState() => _FaderState();
}

class _FaderState extends State<_Fader> {
  double? _drag;
  int? _frame;
  double _lastSent = 0;

  void _begin(DragStartDetails _) {
    widget.select();
    _drag = _lastSent = widget.lane.value;
    HapticFeedback.selectionClick();
    setState(() {});
  }

  void _move(double dy, double travel) {
    final lane = widget.lane;
    if (_drag == null || lane.lock != null) return;
    final delta = dy * (lane.max - lane.min) / travel;
    final next =
        (_drag! - delta * (widget.fine ? .25 : 1)).clamp(lane.min, lane.max);
    if (next == _drag) return;
    setState(() => _drag = next);
    // High-refresh touchscreens can deliver several samples per frame. Paint
    // the fractional position and send only the newest dB step to the player.
    _frame ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frame = null;
      _commit();
    });
  }

  void _commit() {
    if (_drag == null || widget.lane.lock != null) return;
    final next = (_drag! * 10).round() / 10;
    if (next == _lastSent) return;
    _lastSent = next;
    widget.lane.change(next);
  }

  void _finish() {
    if (_drag == null) return;
    _cancelFrame();
    _commit();
    setState(() => _drag = null);
  }

  void _cancelFrame() {
    if (_frame != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(_frame!);
    }
    _frame = null;
  }

  @override
  void dispose() {
    _cancelFrame();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lane = widget.lane;
    final editable = lane.lock == null;
    final value = _drag ?? lane.value;
    final color = editable ? lane.color : _muted;
    final highlighted = widget.selected || _drag != null;
    final label = lane.lock ?? _db(value);
    return Semantics(
      label: lane.title,
      value: editable ? '$label dB' : label,
      increasedValue: editable ? '${_db(lane.step(.1))} dB' : null,
      decreasedValue: editable ? '${_db(lane.step(-.1))} dB' : null,
      slider: editable,
      excludeSemantics: true,
      onTap: widget.select,
      selected: highlighted,
      onIncrease: editable ? () => lane.change(lane.step(.1)) : null,
      onDecrease: editable ? () => lane.change(lane.step(-.1)) : null,
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, box) {
            final labelHeight = box.maxHeight < 220 ? 36.0 : 50.0;
            final thumb = math.min(
              54.0,
              math.min(
                box.maxWidth * 1.55,
                (box.maxHeight - labelHeight) * .30,
              ),
            );
            final travel =
                math.max(1.0, box.maxHeight - labelHeight - thumb - 16);
            return RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: {
                if (editable)
                  VerticalDragGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                          VerticalDragGestureRecognizer>(
                    () => VerticalDragGestureRecognizer(debugOwner: this),
                    (drag) {
                      drag.gestureSettings =
                          const DeviceGestureSettings(touchSlop: 2);
                      drag.dragStartBehavior = DragStartBehavior.down;
                      drag.onStart = _begin;
                      drag.onUpdate = (d) => _move(d.delta.dy, travel);
                      drag.onEnd = (_) => _finish();
                      drag.onCancel = _finish;
                    },
                  ),
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.select,
                onDoubleTap: editable
                    ? () {
                        widget.select();
                        HapticFeedback.selectionClick();
                        lane.change(0);
                      }
                    : null,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: highlighted
                        ? color.withAlpha(20)
                        : lane.id == 'preamp'
                            ? _panel
                            : null,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: CustomPaint(
                          painter: _RailPainter(
                            level: (value - lane.min) / (lane.max - lane.min),
                            thumb: thumb,
                            color: color,
                            selected: highlighted,
                            locked: !editable,
                            bipolar: lane.min < 0,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: labelHeight,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 3,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  lane.label,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: highlighted ? color : Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: highlighted ? color : _muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RailPainter extends CustomPainter {
  const _RailPainter({
    required this.level,
    required this.thumb,
    required this.color,
    required this.selected,
    required this.locked,
    required this.bipolar,
  });
  final double level, thumb;
  final Color color;
  final bool selected, locked, bipolar;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final top = thumb / 2 + 8;
    final bottom = size.height - top;
    final y = bottom - level * (bottom - top);
    final pen = Paint()..strokeCap = StrokeCap.round;
    // A dotted reference at zero and short calibration marks every fifth.
    for (int i = 0; i <= 10; i++) {
      final py = top + (bottom - top) * i / 10;
      final major = i == 0 || i == 10 || (i == 5 && bipolar);
      pen
        ..color = Colors.white.withAlpha(major ? 86 : 27)
        ..strokeWidth = major ? 1.25 : 1;
      for (final sign in [-1, 1]) {
        canvas.drawLine(
          Offset(x + sign * 6, py),
          Offset(x + sign * (major ? 10 : 7), py),
          pen,
        );
      }
    }
    canvas.drawLine(
      Offset(x, top),
      Offset(x, bottom),
      pen
        ..color = const Color(0xFF393D47)
        ..strokeWidth = 3,
    );
    if (!locked) {
      final base = Offset(x, bottom);
      final tip = Offset(x, y);
      canvas.drawLine(
        base,
        tip,
        pen
          ..color = color.withAlpha(100)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
          ..strokeWidth = selected ? 7 : 5,
      );
      canvas.drawLine(
        base,
        tip,
        pen
          ..maskFilter = null
          ..strokeWidth = selected ? 3.5 : 2.5
          ..color = color,
      );
    }
    final width = math.min(34.0, size.width * .78);
    final body =
        Rect.fromCenter(center: Offset(x, y), width: width, height: thumb);
    final cap = RRect.fromRectAndRadius(body, Radius.circular(width * .5));
    canvas.drawRRect(
      cap.shift(const Offset(0, 3)),
      Paint()..color = Colors.black54,
    );
    canvas.drawRRect(
      cap,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF383D46), Color(0xFF242730), Color(0xFF191C23)],
        ).createShader(body),
    );
    canvas.drawRRect(
      cap,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = selected ? color : const Color(0xFF4E535F),
    );
    final a = Offset(x - width * .22, y);
    final b = Offset(x + width * .22, y);
    canvas.drawLine(
      a,
      b,
      pen
        ..color = Colors.black87
        ..strokeWidth = 6,
    );
    canvas.drawLine(
      a,
      b,
      pen
        ..color = selected ? color : const Color(0xFFEAEDF4)
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.level != level ||
      old.thumb != thumb ||
      old.color != color ||
      old.selected != selected ||
      old.locked != locked ||
      old.bipolar != bipolar;
}
