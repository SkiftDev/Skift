import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'classic_lab_style.dart';

import '../../../core/audio/audio_output_service.dart';
import '../../../core/audio/sound_lab_telemetry.dart';
import 'native_eq_response_painter.dart';
import 'sound_lab_controls.dart';
import '../../../core/audio/skift_eq_codec.dart';
import '../../../core/audio/system_equalizer_service.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import 'sound_lab_minimal_widgets.dart';
import 'studio_fx_controls.dart';

class SkiftCompositeResponseCard extends StatelessWidget {
  const SkiftCompositeResponseCard({required this.fx,required this.accent,required this.onTap,super.key});
  final AudioFxState fx;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted=SoundLabMinimalPalette.subtleText(context);
    final lab=SoundLabSession.of(context);
    final studio=ClassicLabStyle.of(context);
    return GestureDetector(
      onTap:onTap,behavior:HitTestBehavior.opaque,
      child:Container(
        padding:const EdgeInsets.fromLTRB(14,10,14,6),
        decoration:BoxDecoration(
          color: studio != null ? Color.alphaBlend(accent.withAlpha(22),context.tokens.surface) : Theme.of(context).brightness == Brightness.dark
              ? SoundLabMinimalPalette.capsuleFill(context)
              : SoundLabMinimalPalette.lightCard,
          borderRadius:BorderRadius.circular(20),border:Border.all(color:accent.withAlpha(70)),),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Expanded(child:Text(fx.activeAutoEq==null?'SUMMED RESPONSE':'SUM + AUTOEQ',style:SkiftTheme.mono(color:accent,size:11,weight:FontWeight.w700))),
            Text(fx.hasChannelSplitEq?'L / R':'STEREO',style:SkiftTheme.mono(color:muted,size:10)),
          ],),
          const SizedBox(height:6),
          SizedBox(height:134,width:double.infinity,child:NativeEqGraph(accent:accent)),
          ValueListenableBuilder<LabReadout?>(
            valueListenable:lab.readout,
            builder:(context,m,_) {
              final line=m==null?'Waiting for native DSP':[
                if(m.bypass)'Bypass' else if(m.preview)'Preview' else 'Live',
                if(m.input.isNotEmpty)'${m.input} → ${m.output}',
                '${m.rate} Hz',
                m.processingRate>m.rate?'2× ${m.processingRate} Hz':'1×',
                'Trim ${m.preamp.toStringAsFixed(1)} dB',
              ].join('  ·  ');
              return Text(line,key:const Key('lab_live_format'),style:SkiftTheme.mono(color:muted,size:10));
            },
          ),
          LabLimiterMeter(accent:accent),
        ],),
      ),
    );
  }
}

class SkiftParametricEqEditor extends StatefulWidget {
  const SkiftParametricEqEditor({
    required this.fx,
    required this.fxCtrl,
    required this.accent,
    this.onSavePreset,
    super.key,
  });

  final AudioFxState fx;
  final AudioFxNotifier fxCtrl;
  final Color accent;
  final VoidCallback? onSavePreset;

  @override
  State<SkiftParametricEqEditor> createState() =>
      _SkiftParametricEqEditorState();
}

class _SkiftParametricEqEditorState
    extends State<SkiftParametricEqEditor> {
  static const double _minLog = 1.3010299956639813; // log10(20)
  static const double _maxLog = 4.301029995663981; // log10(20000)

  String? _selectedBandId;
  bool _draggingNode = false;

  double _freqToNorm(double freqHz) {
    final lg = math.log(freqHz.clamp(20.0, 20000.0)) / math.ln10;
    return ((lg - _minLog) / (_maxLog - _minLog)).clamp(0.0, 1.0);
  }

  double _normToFreq(double norm) {
    final lg = _minLog + norm.clamp(0.0, 1.0) * (_maxLog - _minLog);
    return math.pow(10.0, lg).toDouble().clamp(20.0, 20000.0);
  }

  ParametricEqBand? _resolveSelected(List<ParametricEqBand> bands) {
    if (bands.isEmpty) return null;
    if (_selectedBandId != null) {
      for (final b in bands) {
        if (b.id == _selectedBandId) return b;
      }
    }
    return bands.first;
  }

  Color _colorForBand(ParametricEqBand b) {
    if (!b.enabled) return const Color(0xFF6B6E75);
    return switch (b.channel) {
      EqChannel.left => SkiftPalette.iceCyan,
      EqChannel.right => SkiftPalette.coralRed,
      EqChannel.stereo => widget.accent,
    };
  }

  void _handleCanvasTouch(Offset localPos, Size size, {required bool isStart}) {
    final bands = widget.fx.parametricBands;
    if (bands.isEmpty || size.isEmpty) return;
    final rect=EqPlot.bounds(size);
    if (isStart) {
      // Pick closest node within touch radius
      ParametricEqBand? nearest;
      var bestDist = 42.0;
      for (final b in bands) {
        final nx = EqPlot.x(rect,b.freqHz);
        final ny = EqPlot.y(rect,b.type.usesGain?b.gainDb:0);
        final d = (Offset(nx, ny) - localPos).distance;
        if (d < bestDist) {
          bestDist = d;
          nearest = b;
        }
      }
      if (nearest != null) {
        setState(() {
          _selectedBandId = nearest!.id;
          _draggingNode = true;
        });
        StudioScrollLockScope.maybeOf(context)?.acquire();
        HapticFeedback.selectionClick();
      } else {
        setState(() => _draggingNode = false);
      }
      return;
    }

    if (!_draggingNode) return;
    final selected = _resolveSelected(bands);
    if (selected == null) return;
    final nextFreq=EqPlot.frequency(rect,localPos.dx);
    final nextGain=(EqPlot.gain(rect,localPos.dy)*10).round()/10.0;
    widget.fxCtrl.updateParametricBand(
      selected.id,
      selected.copyWith(
        freqHz: nextFreq.roundToDouble().clamp(20.0, 20000.0),
        gainDb: selected.type.usesGain ? nextGain.clamp(-15.0, 15.0) : 0.0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fx = widget.fx;
    final bands = fx.parametricBands;
    final selected = _resolveSelected(bands);
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);

    return Container(
      key: const Key('skift_eq_parametric_editor'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: SoundLabMinimalPalette.cardSurface(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: hairline, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Interactive Touch & Drag Parametric Node Canvas
          LayoutBuilder(
            builder: (context, constraints) {
              final canvasSize = Size(constraints.maxWidth, 178);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanDown: (d) =>
                    _handleCanvasTouch(d.localPosition, canvasSize, isStart: true),
                onPanUpdate: (d) =>
                    _handleCanvasTouch(d.localPosition, canvasSize, isStart: false),
                onPanEnd: (_) {
                  if (_draggingNode) {
                    setState(() => _draggingNode = false);
                    StudioScrollLockScope.maybeOf(context)?.release();
                  }
                },
                onPanCancel: () {
                  if (_draggingNode) {
                    setState(() => _draggingNode = false);
                    StudioScrollLockScope.maybeOf(context)?.release();
                  }
                },
                child: SizedBox(
                  key: const Key('skift_eq_peq_canvas'),
                  width: canvasSize.width,
                  height: canvasSize.height,
                  child: NativeEqGraph(accent:widget.accent,nodes:true,selected:selected?.id),
                ),
              );
            },
          ),
          const SizedBox(height: 10),

          // 2. Band Selector Pills + Pinned Add Band button
          SizedBox(
            height: 34,
            child: Row(
              children: [
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    children: [
                      for (var i = 0; i < bands.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        _BandPill(
                          key: Key('peq_band_chip_$i'),
                          index: i + 1,
                          band: bands[i],
                          selected: bands[i].id == selected?.id,
                          color: _colorForBand(bands[i]),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedBandId = bands[i].id);
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                if (bands.length < 64) ...[
                  const SizedBox(width: 6),
                  GestureDetector(
                    key: const Key('peq_add_band_button'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.fxCtrl.addParametricBand(freqHz: 1200.0);
                    },
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: widget.accent.withAlpha(24),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: widget.accent.withAlpha(110),
                          width: 0.75,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 15, color: widget.accent),
                          const SizedBox(width: 3),
                          Text(
                            'Add',
                            style: SkiftTheme.mono(
                              color: fg,
                              size: 10.5,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 3. Selected Band Precision Inspector
          if (selected != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: hairline),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  '${selected.type.apoCode} · ${GraphicEqLayouts.formatFreqLabel(selected.freqHz)} Hz',
                  style: SkiftTheme.mono(
                    color: fg,
                    size: 11.2,
                    weight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  key: const Key('peq_toggle_band_enabled'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.fxCtrl.toggleParametricBand(selected.id);
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: selected.enabled
                          ? widget.accent.withAlpha(28)
                          : Colors.white.withAlpha(10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      selected.enabled ? 'ON' : 'MUTED',
                      style: SkiftTheme.mono(
                        color: selected.enabled ? widget.accent : muted,
                        size: 9.8,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (bands.length > 1) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    key: const Key('peq_delete_band_button'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.fxCtrl.removeParametricBand(selected.id);
                    },
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: SkiftPalette.coralRed.withAlpha(210),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),

            // Filter Topology selector (PK / LSC / HSC / LPQ / HPQ / BP)
            SoundLabCapsuleSegment<ParametricFilterType>(
              key: const Key('peq_filter_type_selector'),
              items: ParametricFilterType.values,
              selected: selected.type,
              labelOf: (t) => t.apoCode,
              onSelected: (type) => widget.fxCtrl.updateParametricBand(
                selected.id,
                selected.copyWith(type: type),
              ),
            ),
            const SizedBox(height: 8),

            // Independent L / R / Stereo Channel Routing selector
            SoundLabCapsuleSegment<EqChannel>(
              key: const Key('peq_channel_selector'),
              items: EqChannel.values,
              selected: selected.channel,
              labelOf: (c) => switch (c) {
                EqChannel.stereo => 'Stereo (L+R)',
                EqChannel.left => 'Left Only',
                EqChannel.right => 'Right Only',
              },
              onSelected: (ch) => widget.fxCtrl.updateParametricBand(
                selected.id,
                selected.copyWith(channel: ch),
              ),
            ),
            const SizedBox(height: 10),

            // Frequency (log), Gain, and Q precision faders
            StudioPrecisionFader(
              label: 'Frequency',
              dragLabel:(value)=>'${_normToFreq(value).round()} Hz',
              valueText: '${GraphicEqLayouts.formatFreqLabel(selected.freqHz)} Hz',
              value: _freqToNorm(selected.freqHz),
              min: 0.0,
              max: 1.0,
              defaultValue: _freqToNorm(1000.0),
              compact: true,
              accent: _colorForBand(selected),
              onChanged: (norm) => widget.fxCtrl.updateParametricBand(
                selected.id,
                selected.copyWith(freqHz: _normToFreq(norm).roundToDouble()),
              ),
            ),
            if (selected.type.usesGain)
              StudioPrecisionFader(
                label: 'Gain',
                valueText:
                    '${selected.gainDb >= 0 ? '+' : ''}${selected.gainDb.toStringAsFixed(1)} dB',
                value: selected.gainDb,
                min: -15.0,
                max: 15.0,
                defaultValue: 0.0,
                bipolar: true,
                compact: true,
                accent: _colorForBand(selected),
                onChanged: (g) => widget.fxCtrl.updateParametricBand(
                  selected.id,
                  selected.copyWith(gainDb: (g * 10.0).round() / 10.0),
                ),
              ),
            StudioPrecisionFader(
              label: 'Q Factor (Bandwidth)',
              valueText: selected.q.toStringAsFixed(2),
              value: selected.q.clamp(0.1, 12.0),
              min: 0.1,
              max: 12.0,
              defaultValue: 1.5,
              compact: true,
              accent: _colorForBand(selected),
              onChanged: (q) => widget.fxCtrl.updateParametricBand(
                selected.id,
                selected.copyWith(q: (q * 100.0).round() / 100.0),
              ),
            ),
          ],

          const SizedBox(height: 10),
          Divider(height: 1, color: hairline),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _CompactActionBtn(
                  key: const Key('peq_convert_from_graphic_btn'),
                  label: 'Copy Graphic',
                  onTap: widget.fxCtrl.convertGraphicToParametric,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CompactActionBtn(
                  label: 'Reset PEQ',
                  onTap: widget.fxCtrl.resetParametricBands,
                ),
              ),
              if (widget.onSavePreset != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _CompactActionBtn(
                    label: 'Save',
                    accent: widget.accent,
                    onTap: widget.onSavePreset!,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _BandPill extends StatelessWidget {
  const _BandPill({
    required this.index,
    required this.band,
    required this.selected,
    required this.color,
    required this.onTap,
    super.key,
  });

  final int index;
  final ParametricEqBand band;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: selected
              ? color.withAlpha(isDark ? 38 : 26)
              : (isDark ? Colors.white.withAlpha(8) : context.tokens.surfaceHigh),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? color : Colors.white.withAlpha(18),
            width: selected ? 1.0 : 0.7,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'B$index ${GraphicEqLayouts.formatFreqLabel(band.freqHz)}',
              style: SkiftTheme.mono(
                color: selected ? fg : muted,
                size: 10.2,
                weight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
            if (band.channel != EqChannel.stereo) ...[
              const SizedBox(width: 4),
              Text(
                band.channel.shortLabel,
                style: SkiftTheme.mono(
                  color: color,
                  size: 9.2,
                  weight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SkiftMultiBandFaderDeck extends StatelessWidget {
  const SkiftMultiBandFaderDeck({
    required this.bandCount,
    this.centers,
    required this.gains,
    required this.preampDb,
    required this.autoPreamp,
    required this.accent,
    required this.onBandChanged,
    required this.onPreampChanged,
    this.onResetBands,
    this.onSavePreset,
    super.key,
  });

  final int bandCount;
  final List<double>? centers;
  final List<double> gains;
  final double preampDb;
  final bool autoPreamp;
  final Color accent;
  final void Function(int index, double gainDb) onBandChanged;
  final ValueChanged<double> onPreampChanged;
  final VoidCallback? onResetBands;
  final VoidCallback? onSavePreset;

  @override
  Widget build(BuildContext context) {
    final hairline = SoundLabMinimalPalette.hairline(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final freqs = centers ?? GraphicEqLayouts.freqsForCount(bandCount);
    const slotWidth = 34.0;
    const gap = 6.0;
    const dividerPad = 8.0;
    const dividerWidth = 1.0;
    const trimWidth = 40.0;
    final fullWidth = freqs.length * (slotWidth + gap) - gap +
        dividerPad * 2 + dividerWidth + trimWidth;
    final needsScroll = bandCount > 10;

    return Container(
      key: Key('skift_eq_graphic_${bandCount}b_deck'),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: BoxDecoration(
        color: SoundLabMinimalPalette.cardSurface(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: hairline, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => EqFaderHeader(
              title: '$bandCount-BAND ISO (\u00b115 dB)',
              muted: muted,
              scrollable: needsScroll && constraints.maxWidth < fullWidth,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 248,
            child: Row(
              children: [
                Expanded(
                  child: needsScroll
                      ? ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: freqs.length,
                          separatorBuilder: (_, __) => const SizedBox(width: gap),
                          itemBuilder: (_, i) => SizedBox(
                            width: slotWidth,
                            child: _VerticalBandFader(
                              plusKey: Key('eq_multi_band_${i}_plus'),
                              minusKey: Key('eq_multi_band_${i}_minus'),
                              label: GraphicEqLayouts.formatFreqLabel(freqs[i]),
                              valueDb: i < gains.length ? gains[i] : 0.0,
                              accent: accent,
                              onChanged: (v) => onBandChanged(i, v),
                            ),
                          ),
                        )
                      : Row(
                          children: [
                            for (var i = 0; i < freqs.length; i++)
                              Expanded(
                                child: _VerticalBandFader(
                                  plusKey: Key('eq_multi_band_${i}_plus'),
                                  minusKey: Key('eq_multi_band_${i}_minus'),
                                  label:
                                      GraphicEqLayouts.formatFreqLabel(freqs[i]),
                                  valueDb: i < gains.length ? gains[i] : 0.0,
                                  accent: accent,
                                  onChanged: (v) => onBandChanged(i, v),
                                ),
                              ),
                          ],
                        ),
                ),
                Container(
                  width: dividerWidth,
                  margin: const EdgeInsets.symmetric(horizontal: dividerPad, vertical: 14),
                  color: hairline,
                ),
                SizedBox(
                  width: trimWidth,
                  child: _VerticalBandFader(
                    plusKey: const Key('eq_multi_preamp_plus'),
                    minusKey: const Key('eq_multi_preamp_minus'),
                    range:24,
                    label: autoPreamp ? 'AUTO' : 'PRE',
                    valueDb: preampDb,
                    accent: SkiftPalette.sunnyYellow,
                    locked: autoPreamp,
                    onChanged: onPreampChanged,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: hairline),
          const SizedBox(height: 10),
          Row(
            children: [
              if (onResetBands != null)
                Expanded(
                  child: _CompactActionBtn(
                    label: 'Reset bands',
                    onTap: onResetBands!,
                  ),
                ),
              if (onResetBands != null && onSavePreset != null)
                const SizedBox(width: 8),
              if (onSavePreset != null)
                Expanded(
                  child: _CompactActionBtn(
                    label: 'Save preset',
                    accent: accent,
                    onTap: onSavePreset!,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VerticalBandFader extends StatefulWidget {
  const _VerticalBandFader({
    required this.label,
    this.range=15,
    required this.valueDb,
    required this.accent,
    required this.onChanged,
    this.locked = false,
    this.plusKey,
    this.minusKey,
  });

  final String label;
  final double range;
  final double valueDb;
  final Color accent;
  final ValueChanged<double> onChanged;
  final bool locked;
  final Key? plusKey;
  final Key? minusKey;

  @override
  State<_VerticalBandFader> createState() => _VerticalBandFaderState();
}

class _VerticalBandFaderState extends State<_VerticalBandFader> {
  static const Duration _holdFocusDelay = Duration(milliseconds: 140);

  late double _liveValue;
  bool _dragging = false;
  double _dragStartGlobalY = 0.0;
  double _dragStartValue = 0.0;
  StudioScrollLockController? _heldScrollLock;

  @override
  void initState() {
    super.initState();
    _liveValue = widget.valueDb;
  }

  @override
  void didUpdateWidget(covariant _VerticalBandFader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && (widget.valueDb - oldWidget.valueDb).abs() >= 0.001) {
      _liveValue = widget.valueDb;
    }
  }

  void _acquireScrollLock() {
    if (_heldScrollLock != null) return;
    final lock = StudioScrollLockScope.maybeOf(context);
    if (lock != null) {
      lock.acquire();
      _heldScrollLock = lock;
    }
  }

  void _releaseScrollLock() {
    _heldScrollLock?.release();
    _heldScrollLock = null;
  }

  void _beginHold(double globalY) {
    if (widget.locked) return;
    _acquireScrollLock();
    _dragStartGlobalY = globalY;
    _dragStartValue = _liveValue;
    HapticFeedback.selectionClick();
    if (!_dragging) {
      setState(() => _dragging = true);
    }
  }

  void _updateHold(double globalY, double trackH) {
    if (!_dragging || widget.locked) return;
    final deltaY = _dragStartGlobalY - globalY;
    final rawDb =
        _dragStartValue + (deltaY / math.max(1.0, trackH)) * (2 * widget.range);
    final fine =
        ((rawDb * 10.0).round() / 10.0).clamp(-widget.range, widget.range);
    final current = _liveValue;
    if ((fine - current).abs() >= 0.05) {
      setState(() => _liveValue = fine);
      if (fine.abs() < 0.05 && current.abs() >= 0.05) {
        HapticFeedback.lightImpact();
      }
      widget.onChanged(fine);
    }
  }

  void _endHold() {
    _releaseScrollLock();
    if (_dragging) {
      setState(() => _dragging = false);
    }
  }

  @override
  void dispose() {
    _releaseScrollLock();
    super.dispose();
  }

  void _stepBy(double delta) {
    if (widget.locked) return;
    final current = _liveValue;
    final next = (((current + delta) * 10.0).round() / 10.0).clamp(-widget.range, widget.range);
    if ((next - current).abs() >= 0.01) {
      _liveValue = next;
      if (next.abs() < 0.05 && current.abs() >= 0.05) {
        HapticFeedback.lightImpact();
      }
      widget.onChanged(next);
    }
  }

  String _dialogTitle() {
    final lbl = widget.label.trim();
    if (lbl.isNotEmpty && lbl.codeUnitAt(0) >= 48 && lbl.codeUnitAt(0) <= 57) {
      return '$lbl Hz';
    }
    return lbl == 'Pre' ? 'Preamp' : lbl;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final valueDb = _liveValue;
    final accent = widget.accent;
    final locked = widget.locked;
    final norm = ((valueDb.clamp(-widget.range, widget.range) + widget.range) / (2*widget.range)).clamp(0.0, 1.0);
    final active = valueDb.abs() >= 0.1;

    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: locked
              ? null
              : () => showStudioParamInputDialog(
                    context: context,
                    label: _dialogTitle(),
                    valueText: valueDb.abs() < 0.05
                        ? '0.0 dB'
                        : '${valueDb > 0 ? '+' : ''}${valueDb.toStringAsFixed(1)} dB',
                    value: valueDb,
                    min: -widget.range,
                    max: widget.range,
                    defaultValue: 0.0,
                    accent: accent,
                    onChanged: (v) {
                      _liveValue = v;
                      widget.onChanged(v);
                    },
                  ),
          child: Text(
            valueDb.abs() < 0.05
                ? '0'
                : '${valueDb > 0 ? '+' : ''}${valueDb.toStringAsFixed(1)}',
            maxLines: 1,
            style: SkiftTheme.mono(
              color: active ? accent : muted,
              size: 8.6,
              weight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        EqMeterStepButton(
          key: widget.plusKey,
          isIncrement: true,
          enabled: !locked && valueDb < 14.99,
          accent: accent,
          width: 22,
          height: 18,
          onStep: _stepBy,
        ),
        const SizedBox(height: 5),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final h = constraints.maxHeight;
              final thumbY = (1.0 - norm) * h;
              final midY = h * 0.5;
              final fillTop = math.min(midY, thumbY);
              final fillHeight = (thumbY - midY).abs();

              return RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: locked
                    ? const <Type, GestureRecognizerFactory>{}
                    : <Type, GestureRecognizerFactory>{
                        // Hold-to-focus (140 ms) prevents accidental edits while
                        // tapping or scrolling the Equalizer page.
                        LongPressGestureRecognizer:
                            GestureRecognizerFactoryWithHandlers<
                                LongPressGestureRecognizer>(
                          () => LongPressGestureRecognizer(
                            duration: _holdFocusDelay,
                            debugOwner: this,
                          ),
                          (lp) {
                            lp.onLongPressStart =
                                (d) => _beginHold(d.globalPosition.dy);
                            lp.onLongPressMoveUpdate =
                                (d) => _updateHold(d.globalPosition.dy, h);
                            lp.onLongPressEnd = (_) => _endHold();
                            lp.onLongPressCancel = _endHold;
                          },
                        ),
                        DoubleTapGestureRecognizer:
                            GestureRecognizerFactoryWithHandlers<
                                DoubleTapGestureRecognizer>(
                          () => DoubleTapGestureRecognizer(debugOwner: this),
                          (tap) {
                            tap.onDoubleTap = () {
                              HapticFeedback.selectionClick();
                              setState(() => _liveValue = 0.0);
                              widget.onChanged(0.0);
                            };
                          },
                        ),
                      },
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: h,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 6,
                          height: h,
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withAlpha(18)
                                : context.tokens.border,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        Positioned(
                          top: fillTop,
                          child: Container(
                            width: 6,
                            height: fillHeight,
                            decoration: BoxDecoration(
                              color: accent,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        Positioned(
                          top: (thumbY - 7).clamp(0.0, math.max(0.0, h - 14)),
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: active ? accent : fg,
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF0A0B0E)
                                    : Colors.white,
                                width: 1.8,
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
        const SizedBox(height: 5),
        EqMeterStepButton(
          key: widget.minusKey,
          isIncrement: false,
          enabled: !locked && valueDb > -14.99,
          accent: accent,
          width: 22,
          height: 18,
          onStep: _stepBy,
        ),
        const SizedBox(height: 4),
        Text(
          widget.label,
          maxLines: 1,
          style: SkiftTheme.mono(
            color: muted,
            size: 8.8,
            weight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Skift EQ-style **Per-Device Preset Auto-Assign Card** allowing users to bind
/// the current EQ + Tone + Preamp + Limiter + AutoEQ curve to their active
/// Bluetooth device, Wired headset, USB DAC, or Phone Speaker.
class SkiftDeviceAutoAssignCard extends ConsumerWidget {
  const SkiftDeviceAutoAssignCard({
    required this.accent,
    super.key,
  });

  final Color accent;

  IconData _iconForKind(String kind) {
    return switch (kind) {
      'bluetooth' => Icons.bluetooth_audio_rounded,
      'usb' => Icons.usb_rounded,
      'wired' => Icons.headphones_rounded,
      'hdmi' => Icons.tv_rounded,
      _ => Icons.speaker_phone_rounded,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final output = ref.watch(audioOutputProvider);
    final fx = ref.read(audioFxProvider);
    ref.watch(audioFxProvider.select((value)=>value.deviceAssignments));
    final fxCtrl = ref.read(audioFxProvider.notifier);

    final activeDevice = output.activeDevice;
    final activeKey = AudioFxNotifier.deviceKeyForOutput(activeDevice);
    final activeAssignment = fx.deviceAssignments[activeKey];

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);

    return Container(
      key: const Key('skift_eq_device_assign_card'),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: SoundLabMinimalPalette.capsuleFill(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: activeAssignment != null ? accent.withAlpha(90) : hairline,
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LabAssignments(device:activeDevice,accent:accent),
          const SizedBox(height:8),
          Row(
            children: [
              Icon(
                _iconForKind(activeDevice.kind.name),
                size: 18,
                color: activeAssignment != null ? accent : fg,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Device Auto-Assign',
                      style: context.text.bodyMedium?.copyWith(
                        color: fg,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Active output: ${activeDevice.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: muted,
                        fontSize: 11.4,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                key: const Key('skift_eq_assign_active_device_btn'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  unawaited(fxCtrl.assignCurrentEqToDevice(activeDevice));
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: accent.withAlpha(isDark ? 34 : 24),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: accent.withAlpha(110), width: 0.7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SvgPicture.string(
                        _ios26AssignSvg,
                        width: 13.5,
                        height: 13.5,
                        colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        activeAssignment != null ? 'Update' : 'Assign',
                        style: SkiftTheme.mono(
                          color: fg,
                          size: 10.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (fx.deviceAssignments.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: hairline),
            const SizedBox(height: 8),
            for (final entry in fx.deviceAssignments.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      _iconForKind(entry.deviceKind),
                      size: 15,
                      color: entry.deviceKey == activeKey ? accent : muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${entry.deviceLabel} · ${entry.presetName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: entry.deviceKey == activeKey ? fg : muted,
                          fontSize: 12,
                          fontWeight: entry.deviceKey == activeKey
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(
                          fxCtrl.removeDeviceAssignment(entry.deviceKey),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Dedicated **Free System-Wide Multi-App Equalizer** section inside Sound Lab
/// (gives users Skift Sound Lab's paid multi-app EQ engine for Spotify,
/// YouTube, TikTok, SoundCloud, Chrome, and Games — 100% free).
class SystemWideEqSectionBody extends ConsumerWidget {
  const SystemWideEqSectionBody({
    required this.accent,
    super.key,
  });

  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sys = ref.watch(systemEqualizerProvider);
    final sysCtrl = ref.read(systemEqualizerProvider.notifier);
    final fx = ref.watch(audioFxProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);

    final engineLabel = sys.rootDspActive ? ' · Root DSP' : '';
    final statusSummary = !sys.enabled
        ? (sys.rootDspReady
            ? 'Off · Root DSP ready (all steps verified)'
            : 'Off · Toggle on to equalize external apps')
        : sys.suspendedForInternalPlayback
            ? 'Paused during Skift internal playback'
            : (sys.mode == SystemEqEngineMode.globalMix
                ? (sys.globalMixAttached
                    ? 'Active on Global Output Mix$engineLabel'
                    : 'Waiting for system audio mix...')
                : (sys.attachedCount > 0
                    ? 'Active on ${sys.attachedCount} external player${sys.attachedCount == 1 ? '' : 's'}$engineLabel'
                    : (sys.activeAppsCount > 0
                        ? 'Detected ${sys.activeAppsCount} active player${sys.activeAppsCount == 1 ? '' : 's'}'
                        : (sys.knownApps.isNotEmpty
                            ? 'Ready · ${sys.knownApps.length} known app${sys.knownApps.length == 1 ? '' : 's'} (play audio to attach)'
                            : 'Listening for external music apps...'))));

    return Column(
      key: const Key('fx_module_system_eq'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Minimalist master toggle card (subtle glass surface & 0.6px hairline border)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: SoundLabMinimalPalette.capsuleFill(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withAlpha(sys.enabled ? 34 : 18)
                  : Colors.black.withAlpha(sys.enabled ? 24 : 14),
              width: 0.6,
            ),
          ),
          child: SoundLabToggleRow(
            key: const Key('system_eq_master_toggle'),
            icon: Icon(
              Icons.surround_sound_rounded,
              size: 22,
              color: sys.enabled ? accent : fg,
            ),
            title: 'System-Wide Equalizer',
            subtitle: statusSummary,
            value: sys.enabled,
            onChanged: (next) async {
              await sysCtrl.setEnabled(next);
              if (next) {
                await sysCtrl.syncFromFx(fx);
              }
            },
          ),
        ),
        const SizedBox(height: 16),

        // Engine Routing Mode (Global Mix vs Known Players)
        Text(
          'PROCESSING MODE',
          style: SkiftTheme.mono(
            color: muted,
            size: 10.2,
            weight: FontWeight.w700,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 8),
        SoundLabCapsuleSegment<SystemEqEngineMode>(
          key: const Key('system_eq_mode_selector'),
          items: SystemEqEngineMode.values,
          selected: sys.mode,
          labelOf: (m) => m.label,
          onSelected: (m) async {
            await sysCtrl.setMode(m);
            if (sys.enabled) {
              await sysCtrl.syncFromFx(fx);
            }
          },
        ),
        const SizedBox(height: 6),
        Text(
          sys.mode == SystemEqEngineMode.globalMix
              ? 'Global Output Mix equalizes YouTube, TikTok, Chrome, Games, and Spotify automatically with zero root or ADB, and auto-pauses when Skift plays.'
              : 'Known Players attaches exclusively to external apps that broadcast Android audio sessions (Spotify, YouTube Music, Tidal, VLC, SoundCloud).',
          style: context.text.bodySmall?.copyWith(
            color: muted,
            fontSize: 11.8,
            height: 1.35,
          ),
        ),
        if (sys.lastError != null && sys.lastError!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Engine notice: ${sys.lastError}',
            style: context.text.bodySmall?.copyWith(
              color: SkiftPalette.coralRed,
              fontSize: 11.6,
            ),
          ),
        ],
        const SizedBox(height: 16),

        // Known External Players Per-App Switcher
        Text(
          'DETECTED EXTERNAL APPS',
          style: SkiftTheme.mono(
            color: muted,
            size: 10.2,
            weight: FontWeight.w700,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: SoundLabMinimalPalette.capsuleFill(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: hairline, width: 0.7),
          ),
          child: sys.knownApps.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Play music in Spotify, YouTube Music, SoundCloud, or VLC while System-Wide EQ is on — detected players appear here with individual toggles.',
                    style: context.text.bodySmall?.copyWith(
                      color: muted,
                      fontSize: 12,
                      height: 1.38,
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < sys.knownApps.length; i++) ...[
                      if (i > 0 && ClassicLabStyle.of(context) == null) Divider(height: 1, color: hairline),
                      Container(
                        margin: ClassicLabStyle.of(context) == null ? null : const EdgeInsets.only(bottom: 7),
                        decoration: ClassicLabStyle.of(context) == null ? null : BoxDecoration(
                          color: sys.knownApps[i].isActive ? accent.withAlpha(30) : context.tokens.surfaceHigh,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        padding: EdgeInsets.symmetric(vertical: 10, horizontal: ClassicLabStyle.of(context) == null ? 0 : 10),
                        child: Row(
                          children: [
                            _TrackedAppIcon(
                              app: sys.knownApps[i],
                              accent: accent,
                              muted: muted,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sys.knownApps[i].appName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodyMedium?.copyWith(
                                      color: fg,
                                      fontSize: 13.8,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    sys.knownApps[i].isActive
                                        ? 'Playing'
                                        : 'Detected',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      color: sys.knownApps[i].isActive
                                          ? accent
                                          : muted,
                                      fontSize: 11.2,
                                      fontWeight: sys.knownApps[i].isActive
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SkiftLuxurySwitch(
                              value: sys.knownApps[i].enabled,
                              semanticsLabel: sys.knownApps[i].appName,
                              onChanged: (v) => sysCtrl.setPackageEnabled(
                                sys.knownApps[i].packageName,
                                v,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 16),

        // Opt-in System-Wide 100-Step Precise Volume Card
        Container(
          key: const Key('system_eq_precise_volume_card'),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: BoxDecoration(
            color: SoundLabMinimalPalette.capsuleFill(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: sys.preciseVolumeEnabled
                  ? accent.withAlpha(95)
                  : hairline,
              width: 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoundLabToggleRow(
                key: const Key('system_eq_precise_volume_toggle'),
                icon: Icon(
                  Icons.volume_up_rounded,
                  size: 21,
                  color: sys.preciseVolumeEnabled ? accent : fg,
                ),
                title: 'Precise Volume (1% Steps)',
                subtitle: sys.preciseVolumeEnabled
                    ? 'Active across external apps · ${sys.preciseVolumePercent}% (${sys.preciseFineGainDb.abs() < 0.05 ? '0.0' : sys.preciseFineGainDb.toStringAsFixed(1)} dB trim)'
                    : 'Override Android’s ${sys.systemVolumeSteps}-step volume with 100 fine 1% steps in System-Wide EQ.',
                value: sys.preciseVolumeEnabled,
                onChanged: (next) async {
                  await sysCtrl.setPreciseVolumeEnabled(next);
                },
              ),
              if (sys.preciseVolumeEnabled) ...[
                const SizedBox(height: 6),
                Divider(height: 1, color: hairline),
                const SizedBox(height: 10),
                Row(
                  children: [
                    GestureDetector(
                      key: const Key('system_eq_precise_vol_minus'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(sysCtrl.stepPreciseVolume(-1));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withAlpha(9)
                              : Colors.black.withAlpha(7),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withAlpha(22)
                                : Colors.black.withAlpha(16),
                            width: 0.6,
                          ),
                        ),
                        child: Text(
                          '-1%',
                          style: SkiftTheme.mono(
                            color: fg.withAlpha(225),
                            size: 10.5,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          activeTrackColor: accent,
                          inactiveTrackColor: isDark
                              ? Colors.white.withAlpha(24)
                              : context.tokens.border,
                          thumbColor: fg,
                          overlayColor: accent.withAlpha(32),
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 7.5,
                          ),
                        ),
                        child: Slider(
                          key: const Key('system_eq_precise_vol_slider'),
                          value: sys.preciseVolumePercent.toDouble(),
                          min: 0,
                          max: 100,
                          divisions: 100,
                          onChanged: (v) =>
                              unawaited(sysCtrl.setPreciseVolumePercent(v.round())),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      key: const Key('system_eq_precise_vol_plus'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(sysCtrl.stepPreciseVolume(1));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withAlpha(9)
                              : Colors.black.withAlpha(7),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withAlpha(22)
                                : Colors.black.withAlpha(16),
                            width: 0.6,
                          ),
                        ),
                        child: Text(
                          '+1%',
                          style: SkiftTheme.mono(
                            color: fg.withAlpha(225),
                            size: 10.5,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Tip: Use -1% / +1% in your notification shade while inside YouTube Music or Spotify.',
                  style: context.text.bodySmall?.copyWith(
                    color: muted,
                    fontSize: 11.0,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Root DSP AudioFlinger Module Status Card (APatch / Magisk / KernelSU)
        _RootDspModuleCard(
          sys: sys,
          sysCtrl: sysCtrl,
          accent: accent,
          fg: fg,
          muted: muted,
          hairline: hairline,
          isDark: isDark,
        ),
        const SizedBox(height: 16),

        // Per-Device Auto-Assign Manager
        SkiftDeviceAutoAssignCard(accent: accent),
        const SizedBox(height: 16),

        // Optional ADB DUMP Advanced Permission Helper Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: SoundLabMinimalPalette.capsuleFill(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: hairline, width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    sys.hasDumpPermission
                        ? Icons.verified_rounded
                        : Icons.terminal_rounded,
                    size: 17,
                    color: sys.hasDumpPermission ? accent : muted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sys.hasDumpPermission
                          ? 'ADB Advanced Permission Granted'
                          : 'Optional ADB Advanced Tracking',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium?.copyWith(
                        color: fg,
                        fontSize: 13.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Most phones work out of the box with Global Output Mix. On strict OEM ROMs, you can optionally grant DUMP via ADB:',
                style: context.text.bodySmall?.copyWith(
                  color: muted,
                  fontSize: 11.6,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                key: const Key('system_eq_copy_adb_btn'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Clipboard.setData(
                    const ClipboardData(
                      text: SystemEqualizerController.adbDumpGrantCommand,
                    ),
                  );
                },
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.black.withAlpha(110)
                        : SoundLabMinimalPalette.lightCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: hairline, width: 0.7),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          SystemEqualizerController.adbDumpGrantCommand,
                          style: SkiftTheme.mono(
                            color: fg,
                            size: 9.8,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.copy_rounded, size: 15, color: accent),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TrackedAppIcon extends StatelessWidget {
  const _TrackedAppIcon({
    required this.app,
    required this.accent,
    required this.muted,
  });

  final TrackedExternalApp app;
  final Color accent;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Uint8List? bytes;
    if (app.iconBase64 != null && app.iconBase64!.isNotEmpty) {
      try {
        bytes = base64Decode(app.iconBase64!);
      } catch (_) {
        bytes = null;
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 36,
        height: 36,
        color: isDark ? Colors.white.withAlpha(12) : context.tokens.surfaceHigh,
        child: bytes != null && bytes.isNotEmpty
            ? Image.memory(
                bytes,
                width: 36,
                height: 36,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.music_note_rounded,
                  size: 19,
                  color: app.isActive ? accent : muted,
                ),
              )
            : Icon(
                Icons.music_note_rounded,
                size: 19,
                color: app.isActive ? accent : muted,
              ),
      ),
    );
  }
}

class _CompactActionBtn extends StatelessWidget {
  const _CompactActionBtn({
    required this.label,
    required this.onTap,
    this.accent,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: accent != null
              ? accent!.withAlpha(isDark ? 28 : 22)
              : (isDark ? Colors.white.withAlpha(8) : context.tokens.surfaceHigh),
          borderRadius: BorderRadius.circular(12),
          border: accent != null
              ? Border.all(color: accent!.withAlpha(95), width: 0.7)
              : null,
        ),
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              color: fg,
              fontSize: 12.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _RootDspModuleCard extends StatefulWidget {
  const _RootDspModuleCard({
    required this.sys,
    required this.sysCtrl,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.hairline,
    required this.isDark,
  });

  final SystemEqualizerState sys;
  final SystemEqualizerController sysCtrl;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color hairline;
  final bool isDark;

  @override
  State<_RootDspModuleCard> createState() => _RootDspModuleCardState();
}

class _RootDspModuleCardState extends State<_RootDspModuleCard> {
  void _openSetupModal() {
    HapticFeedback.selectionClick();
    unawaited(widget.sysCtrl.refresh());
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _RootDspSetupModal(accent: widget.accent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sys = widget.sys;
    final accent = widget.accent;
    final fg = widget.fg;
    final muted = widget.muted;
    final hairline = widget.hairline;
    final isDark = widget.isDark;

    final stepsDone = sys.completedRootSteps;
    final badgeText = sys.rootDspActive
        ? 'ACTIVE'
        : (sys.rootDspReady ? 'READY' : '$stepsDone/3 STEPS');
    final badgeColor = sys.rootDspReady ? accent : muted;

    final subtitle = sys.rootDspReady
        ? (sys.varispeedHookActive
            ? 'All steps verified · Full Sound Lab FX & Varispeed live'
            : 'All steps verified · Ready for external music players')
        : 'Complete all 3 setup steps (Root + Vector) to unlock full external FX';

    return GestureDetector(
      key: const Key('system_eq_root_dsp_card'),
      behavior: HitTestBehavior.opaque,
      onTap: _openSetupModal,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: SoundLabMinimalPalette.capsuleFill(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: sys.rootDspReady ? accent.withAlpha(110) : hairline,
            width: 0.8,
          ),
        ),
        child: Row(
          children: [
            Icon(
              sys.rootDspReady
                  ? Icons.memory_rounded
                  : Icons.checklist_rounded,
              size: 19,
              color: sys.rootDspReady ? accent : muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Root DSP Engine',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyMedium?.copyWith(
                            color: fg,
                            fontSize: 13.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withAlpha(isDark ? 34 : 22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badgeText,
                          style: SkiftTheme.mono(
                            color: badgeColor,
                            size: 8.8,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: muted,
                      fontSize: 11.2,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              key: const Key('system_eq_open_root_guide_btn'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withAlpha(10)
                    : context.tokens.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.string(
                    _ios26GuideSvg,
                    width: 13.5,
                    height: 13.5,
                    colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    sys.rootDspReady ? 'Guide' : 'Setup',
                    style: SkiftTheme.mono(
                      color: fg,
                      size: 10.4,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RootDspSetupModal extends ConsumerStatefulWidget {
  const _RootDspSetupModal({required this.accent});

  final Color accent;

  @override
  ConsumerState<_RootDspSetupModal> createState() => _RootDspSetupModalState();
}

class _RootDspSetupModalState extends ConsumerState<_RootDspSetupModal> {
  static const String _vectorGithubUrl = 'https://github.com/JingMatrix/Vector';

  bool _savingZip = false;
  bool _rechecking = false;
  String? _zipStatus;
  bool _zipIsError = false;

  Future<void> _openVectorGithub() async {
    HapticFeedback.selectionClick();
    final opened = await ref
        .read(systemEqualizerProvider.notifier)
        .openExternalUrl(_vectorGithubUrl);
    if (!opened) {
      await Clipboard.setData(const ClipboardData(text: _vectorGithubUrl));
      if (mounted) {
        setState(() {
          _zipStatus = 'Copied $_vectorGithubUrl';
          _zipIsError = false;
        });
      }
    }
  }

  Future<void> _downloadZip() async {
    if (_savingZip) return;
    HapticFeedback.selectionClick();
    setState(() {
      _savingZip = true;
      _zipStatus = null;
      _zipIsError = false;
    });
    final res =
        await ref.read(systemEqualizerProvider.notifier).downloadRootModuleZip();
    if (!mounted) return;
    setState(() {
      _savingZip = false;
      if (res.success) {
        _zipStatus =
            'Saved to ${res.displayPath ?? 'Downloads/SkiftSoundLab-RootDSP-v1.0.zip'}';
        _zipIsError = false;
      } else {
        _zipStatus = res.error ?? 'Could not save module ZIP';
        _zipIsError = true;
      }
    });
  }

  Future<void> _recheckStatus() async {
    if (_rechecking) return;
    HapticFeedback.selectionClick();
    setState(() => _rechecking = true);
    await ref.read(systemEqualizerProvider.notifier).refresh();
    if (mounted) {
      setState(() => _rechecking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sys = ref.watch(systemEqualizerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final accent = widget.accent;

    final step1Done = sys.xposedVerified;
    final step2Done = sys.rootDspInstalled;
    final step3Done = sys.xposedModuleActive || sys.varispeedHookActive;
    final allDone = sys.rootDspReady;

    return DraggableScrollableSheet(
      initialChildSize: 0.84,
      minChildSize: 0.55,
      maxChildSize: 0.94,
      expand: false,
      builder: (ctx, scrollCtrl) => Container(
        key: const Key('root_dsp_setup_modal'),
        decoration: BoxDecoration(
          color: isDark ? SkiftPalette.graphite : SoundLabMinimalPalette.lightCard,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
                child: Row(
                  children: [
                    Icon(
                      allDone
                          ? Icons.verified_rounded
                          : Icons.checklist_rounded,
                      size: 20,
                      color: allDone ? accent : fg,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Root DSP Setup Checklist',
                            style: context.text.titleMedium?.copyWith(
                              color: fg,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            allDone
                                ? 'All steps verified · Root DSP Engine unlocked'
                                : 'All 3 steps required before Root DSP activates',
                            style: context.text.bodySmall?.copyWith(
                              color: allDone ? accent : muted,
                              fontSize: 11.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: muted, size: 20),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: hairline),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  children: [
                    // Gate explanation banner (neutral surface to avoid color clutter)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withAlpha(8)
                            : context.tokens.surfaceHigh,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: hairline, width: 0.75),
                      ),
                      child: Text(
                        allDone
                            ? 'AudioFlinger DSP + Vector/Xposed varispeed hooks are both detected. External apps (YouTube Music, Spotify, Apple Music, TIDAL, etc.) now receive identical Skift Sound Lab FX.'
                            : 'Root DSP stays safely locked until BOTH the AudioFlinger module and Vector/Xposed music speed hooks are detected. Without speed hooks, Nightcore & Slowed+Reverb will not sound right.',
                        style: context.text.bodySmall?.copyWith(
                          color: fg.withAlpha(220),
                          fontSize: 11.6,
                          height: 1.38,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // STEP 1: Root + Zygisk + Vector
                    _SetupStepCard(
                      stepNumber: 1,
                      title: 'Install Zygisk & Vector (Xposed)',
                      done: step1Done,
                      accent: accent,
                      fg: fg,
                      muted: muted,
                      hairline: hairline,
                      isDark: isDark,
                      body:
                          'Requires a rooted phone (APatch, Magisk, or KernelSU) with Zygisk / ReZygisk enabled. Download the Vector Xposed module from GitHub, flash it in your root manager, and reboot.',
                      action: _ModalActionButton(
                        key: const Key('root_setup_open_vector_btn'),
                        icon: Icons.open_in_new_rounded,
                        label: 'Open Vector on GitHub',
                        accent: accent,
                        fg: fg,
                        isDark: isDark,
                        onTap: _openVectorGithub,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // STEP 2: Download & Flash Skift Root DSP Module
                    _SetupStepCard(
                      stepNumber: 2,
                      title: 'Flash Skift Root DSP Module',
                      done: step2Done,
                      accent: accent,
                      fg: fg,
                      muted: muted,
                      hairline: hairline,
                      isDark: isDark,
                      body:
                          'Download SkiftSoundLab-RootDSP-v1.0.zip to your Downloads folder, install it in APatch / Magisk / KernelSU, and reboot so AudioFlinger loads the Skift DSP library.',
                      action: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ModalActionButton(
                            key: const Key('system_eq_download_root_zip_btn'),
                            icon: _savingZip
                                ? Icons.hourglass_top_rounded
                                : Icons.download_rounded,
                            label: _savingZip
                                ? 'Saving Module ZIP...'
                                : (step2Done
                                    ? 'Re-download Root Module ZIP'
                                    : 'Download Root Module ZIP'),
                            accent: accent,
                            fg: fg,
                            isDark: isDark,
                            onTap: _downloadZip,
                          ),
                          if (_zipStatus != null) ...[
                            const SizedBox(height: 7),
                            Text(
                              _zipStatus!,
                              style: SkiftTheme.mono(
                                color: _zipIsError
                                    ? SkiftPalette.coralRed
                                    : accent,
                                size: 10.0,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // STEP 3: Enable Skift in Vector & Scope Music Players
                    _SetupStepCard(
                      stepNumber: 3,
                      title: 'Enable Skift in Vector & Scope Players',
                      done: step3Done,
                      accent: accent,
                      fg: fg,
                      muted: muted,
                      hairline: hairline,
                      isDark: isDark,
                      body:
                          'Open Vector Manager → Modules → enable Skift. Keep Skift checked (for instant detection) and tick your music apps (YouTube Music, Spotify, Apple Music, TIDAL, SoundCloud, Amazon Music, Deezer, VLC, etc.), then force-stop and reopen your music app.',
                      action: sys.varispeedHookApps.isNotEmpty
                          ? Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Active hooks: ${sys.varispeedHookApps.join(', ')}',
                                style: SkiftTheme.mono(
                                  color: accent,
                                  size: 9.8,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 16),

                    // Re-check status button
                    _ModalActionButton(
                      key: const Key('root_setup_recheck_btn'),
                      icon: _rechecking
                          ? Icons.sync_rounded
                          : Icons.refresh_rounded,
                      label: _rechecking
                          ? 'Checking Device Status...'
                          : 'Re-check Setup Status',
                      accent: accent,
                      fg: fg,
                      isDark: isDark,
                      onTap: _recheckStatus,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SetupStepCard extends StatelessWidget {
  const _SetupStepCard({
    required this.stepNumber,
    required this.title,
    required this.done,
    required this.body,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.hairline,
    required this.isDark,
    this.action,
  });

  final int stepNumber;
  final String title;
  final bool done;
  final String body;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color hairline;
  final bool isDark;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: SoundLabMinimalPalette.capsuleFill(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: done ? accent.withAlpha(70) : hairline,
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done
                      ? accent.withAlpha(isDark ? 45 : 32)
                      : muted.withAlpha(28),
                  border: Border.all(
                    color: done ? accent : muted.withAlpha(110),
                    width: 1,
                  ),
                ),
                alignment: Alignment.center,
                child: done
                    ? Icon(Icons.check_rounded, size: 13, color: accent)
                    : Text(
                        '$stepNumber',
                        style: SkiftTheme.mono(
                          color: fg,
                          size: 10.5,
                          weight: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(
                    color: fg,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                done ? 'DONE' : 'TODO',
                style: SkiftTheme.mono(
                  color: done ? accent : muted,
                  size: 9.2,
                  weight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            body,
            style: context.text.bodySmall?.copyWith(
              color: muted,
              fontSize: 11.4,
              height: 1.38,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            action!,
          ],
        ],
      ),
    );
  }
}

const String _ios26GuideSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.5 6.4C4.5 5.2 5.4 4.3 6.6 4.5C8.5 4.8 10.4 5.5 12 6.8C13.6 5.5 15.5 4.8 17.4 4.5C18.6 4.3 19.5 5.2 19.5 6.4V17.4C19.5 18.4 18.8 19.2 17.8 19.4C15.8 19.7 13.8 20.3 12 21.3C10.2 20.3 8.2 19.7 6.2 19.4C5.2 19.2 4.5 18.4 4.5 17.4V6.4Z"
        fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M12 6.8V21.1" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"/>
  <path d="M7.5 9.8H9.8M14.2 9.8H16.5M14.2 13.2H16.5" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>
</svg>
''';

const String _ios26AssignSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M10.2 13.8L13.8 10.2" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>
  <path d="M8.8 16.4L7.4 17.8C5.9 19.3 3.5 19.3 2 17.8C0.5 16.3 0.5 13.9 2 12.4L4.8 9.6C6.3 8.1 8.7 8.1 10.2 9.6"
        transform="translate(2.5 0)" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
  <path d="M11.3 14.4C12.8 15.9 15.2 15.9 16.7 14.4L19.5 11.6C21 10.1 21 7.7 19.5 6.2C18 4.7 15.6 4.7 14.1 6.2L12.7 7.6"
        transform="translate(-1 0)" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
  <circle cx="18.2" cy="18.2" r="3.6" fill="currentColor" fill-opacity="0.20" stroke="currentColor" stroke-width="1.5"/>
  <path d="M18.2 16.7V19.7M16.7 18.2H19.7" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
</svg>
''';

class _ModalActionButton extends StatelessWidget {
  const _ModalActionButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.fg,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final Color fg;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hairline = SoundLabMinimalPalette.hairline(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withAlpha(11)
              : context.tokens.surfaceHigh,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: hairline, width: 0.75),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: fg.withAlpha(210)),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  color: fg,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tactile Bass & Treble rotary tone deck embedded directly inside the Equalizer,
/// styled with side-mounted label/percentage readouts, matte circular dials with
/// crisp white radial indicator notches, glowing mint-green (Bass) & cyan-blue
/// (Treble) outer arcs, left quick-toggle pills (`Equ`, `Limit`, Tone), and an
/// expandable Frequency & Q tuning drawer.
class EqualizerToneKnobDeck extends StatefulWidget {
  const EqualizerToneKnobDeck({
    required this.fx,
    required this.fxCtrl,
    required this.accent,
    super.key,
  });

  final AudioFxState fx;
  final AudioFxNotifier fxCtrl;
  final Color accent;

  static const Color bassArcColor = Color(0xFF4EE88B);
  static const Color trebleArcColor = Color(0xFF38B6FF);

  @override
  State<EqualizerToneKnobDeck> createState() => _EqualizerToneKnobDeckState();
}

class _EqualizerToneKnobDeckState extends State<EqualizerToneKnobDeck> {
  bool _showTuning = false;

  String _signedDb(double db) {
    if (db.abs() < 0.05) return '0.0 dB';
    return '${db > 0 ? '+' : ''}${db.toStringAsFixed(1)} dB';
  }

  void _handleBassChanged(double nextDb) {
    if (!widget.fx.toneEnabled && nextDb.abs() >= 0.05) {
      widget.fxCtrl.setToneEnabled(true);
    }
    widget.fxCtrl.setBassGainDb(nextDb);
  }

  void _handleTrebleChanged(double nextDb) {
    if (!widget.fx.toneEnabled && nextDb.abs() >= 0.05) {
      widget.fxCtrl.setToneEnabled(true);
    }
    widget.fxCtrl.setTrebleGainDb(nextDb);
  }

  @override
  Widget build(BuildContext context) {
    final fx = widget.fx;
    final fxCtrl = widget.fxCtrl;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final bassColor = isDark
        ? EqualizerToneKnobDeck.bassArcColor
        : SoundLabMinimalPalette.lightStudioGreen;
    final trebleColor = isDark
        ? EqualizerToneKnobDeck.trebleArcColor
        : SoundLabMinimalPalette.lightStudioBlue;

    final cardBg = SoundLabMinimalPalette.cardSurface(context);

    return Container(
      key: const Key('eq_tone_knob_deck'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hairline, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left stacked quick-toggle pills (Equ / Limit / Tone / Shelf Tuning)
              SizedBox(
                width: 56,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _EqDeckQuickPill(
                      key: const Key('eq_tone_deck_equ_pill'),
                      label: 'Equ',
                      active: fx.eqEnabled && !fx.masterBypass,
                      accent: widget.accent,
                      fg: fg,
                      muted: muted,
                      hairline: hairline,
                      isDark: isDark,
                      onTap: () => fxCtrl.setEqEnabled(!fx.eqEnabled),
                    ),
                    const SizedBox(height: 6),
                    _EqDeckQuickPill(
                      key: const Key('eq_tone_deck_limit_pill'),
                      label: 'Limit',
                      active: fx.limiterEnabled && !fx.masterBypass,
                      accent: widget.accent,
                      fg: fg,
                      muted: muted,
                      hairline: hairline,
                      isDark: isDark,
                      onTap: () => fxCtrl.setLimiterEnabled(!fx.limiterEnabled),
                    ),
                    const SizedBox(height: 6),
                    _EqDeckQuickPill(
                      key: const Key('eq_tone_deck_tone_pill'),
                      icon: Icons.graphic_eq_rounded,
                      active: fx.toneEnabled && !fx.masterBypass,
                      accent: bassColor,
                      fg: fg,
                      muted: muted,
                      hairline: hairline,
                      isDark: isDark,
                      onTap: () => fxCtrl.setToneEnabled(!fx.toneEnabled),
                    ),
                    const SizedBox(height: 6),
                    GestureDetector(
                      key: const Key('eq_tone_deck_reset_btn'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _showTuning = !_showTuning);
                      },
                      onLongPress: () {
                        HapticFeedback.mediumImpact();
                        fxCtrl.resetToneModule();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        height: 27,
                        decoration: BoxDecoration(
                          color: _showTuning
                              ? (isDark
                                  ? const Color(0xFF23252A)
                                  : widget.accent.withAlpha(26))
                              : (isDark
                                  ? const Color(0xFF131418)
                                  : SoundLabMinimalPalette.lightWell),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _showTuning
                                ? widget.accent.withAlpha(isDark ? 150 : 170)
                                : hairline,
                            width: _showTuning ? 1.0 : 0.75,
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            Icons.tune_rounded,
                            size: 14,
                            color: _showTuning ? widget.accent : muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Right cockpit: enlarged twin Bass & Treble rotary dials
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: (fx.toneEnabled && !fx.masterBypass) ? 1.0 : 0.48,
                    child: Row(
                      children: [
                        Expanded(
                          child: _EqualizerArcRotaryDial(
                            key: const Key('eq_bass_knob'),
                            label: 'Bass',
                            valueDb: fx.bassGainDb,
                            minDb: 0.0,
                            maxDb: 15.0,
                            arcColor: bassColor,
                            fg: fg,
                            muted: muted,
                            isDark: isDark,
                            enabled: fx.toneEnabled && !fx.masterBypass,
                            onChanged: _handleBassChanged,
                            onReset: () => fxCtrl.setBassGainDb(0.0),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _EqualizerArcRotaryDial(
                            key: const Key('eq_treble_knob'),
                            label: 'Treble',
                            valueDb: fx.trebleGainDb,
                            minDb: 0.0,
                            maxDb: 15.0,
                            arcColor: trebleColor,
                            fg: fg,
                            muted: muted,
                            isDark: isDark,
                            enabled: fx.toneEnabled && !fx.masterBypass,
                            onChanged: _handleTrebleChanged,
                            onReset: () => fxCtrl.setTrebleGainDb(0.0),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Expandable Frequency & Q shelf tuning drawer (Bass 50–200 Hz / Treble 3–12 kHz)
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(height: 1, color: hairline),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'TONE SHELF TUNING · 64-BIT BASS-SAFE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SkiftTheme.mono(
                            color: muted,
                            size: 9.4,
                            weight: FontWeight.w700,
                            letterSpacing: 0.75,
                          ),
                        ),
                      ),
                      GestureDetector(
                        key: const Key('eq_tone_tuning_reset'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          fxCtrl.resetToneModule();
                        },
                        child: Text(
                          'Reset',
                          style: SkiftTheme.mono(
                            color: widget.accent,
                            size: 10.2,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: StudioPrecisionFader(
                          key: const Key('eq_bass_freq_fader'),
                          label: 'Bass Freq',
                          valueText: '${fx.bassFreqHz.round()} Hz',
                          value: fx.bassFreqHz,
                          min: 20.0,
                          max: 250.0,
                          defaultValue: 90.0,
                          compact: true,
                          accent: bassColor,
                          onChanged: fxCtrl.setBassFreqHz,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: StudioPrecisionFader(
                          key: const Key('eq_bass_q_fader'),
                          label: 'Bass Q',
                          valueText: fx.bassQ.toStringAsFixed(2),
                          value: fx.bassQ,
                          min: 0.10,
                          max: 2.00,
                          defaultValue: 0.80,
                          compact: true,
                          accent: bassColor,
                          onChanged: fxCtrl.setBassQ,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: StudioPrecisionFader(
                          key: const Key('eq_treble_freq_fader'),
                          label: 'Treble Freq',
                          valueText: '${(fx.trebleFreqHz / 1000.0).toStringAsFixed(1)} kHz',
                          value: fx.trebleFreqHz,
                          min: 5000.0,
                          max: 15000.0,
                          defaultValue: 10000.0,
                          compact: true,
                          accent: trebleColor,
                          onChanged: fxCtrl.setTrebleFreqHz,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: StudioPrecisionFader(
                          key: const Key('eq_treble_q_fader'),
                          label: 'Treble Q',
                          valueText: fx.trebleQ.toStringAsFixed(2),
                          value: fx.trebleQ,
                          min: 0.10,
                          max: 2.00,
                          defaultValue: 0.60,
                          compact: true,
                          accent: trebleColor,
                          onChanged: fxCtrl.setTrebleQ,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bass ${_signedDb(fx.bassGainDb)} @ ${fx.bassFreqHz.round()} Hz · Treble ${_signedDb(fx.trebleGainDb)} @ ${(fx.trebleFreqHz / 1000.0).toStringAsFixed(1)} kHz',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 9.6,
                      weight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            crossFadeState: _showTuning
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 180),
          ),
        ],
      ),
    );
  }
}

class _EqDeckQuickPill extends StatelessWidget {
  const _EqDeckQuickPill({
    this.label,
    this.icon,
    required this.active,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.hairline,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final String? label;
  final IconData? icon;
  final bool active;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color hairline;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 27,
        decoration: BoxDecoration(
          color: active
              ? (isDark ? const Color(0xFF23252A) : accent.withAlpha(26))
              : (isDark
                  ? const Color(0xFF131418)
                  : SoundLabMinimalPalette.lightWell),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? accent.withAlpha(isDark ? 150 : 170)
                : hairline,
            width: active ? 1.0 : 0.75,
          ),
        ),
        child: Center(
          child: icon != null
              ? Icon(
                  icon,
                  size: 14,
                  color: active ? fg : muted,
                )
              : Text(
                  label ?? '',
                  maxLines: 1,
                  style: context.text.bodySmall?.copyWith(
                    color: active ? fg : muted,
                    fontSize: 11.4,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    letterSpacing: 0.1,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Matte circular rotary dial with side-mounted label + percentage readout,
/// glowing outer colored arc, and crisp white radial indicator tick.
class _EqualizerArcRotaryDial extends StatefulWidget {
  const _EqualizerArcRotaryDial({
    required this.label,
    required this.valueDb,
    this.minDb = -12.0,
    this.maxDb = 12.0,
    required this.arcColor,
    required this.fg,
    required this.muted,
    required this.isDark,
    required this.enabled,
    required this.onChanged,
    required this.onReset,
    super.key,
  });

  final String label;
  final double valueDb;
  final double minDb;
  final double maxDb;
  final Color arcColor;
  final Color fg;
  final Color muted;
  final bool isDark;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final VoidCallback onReset;

  @override
  State<_EqualizerArcRotaryDial> createState() => _EqualizerArcRotaryDialState();
}

/// Pure frame-by-frame relative angular tracker for rotary dials (Skift EQ-style).
///
/// Uses Flutter screen coordinates (`+X` right, `+Y` down) where `atan2(dy, dx)`
/// increases clockwise. Tracks incremental angular deltas with `±π` seam
/// normalization, an inner center dead-zone, per-frame jitter clamping, and
/// strictly bounded `[0.0, 1.0]` stops over a ~300° (`5.236 rad`) travel arc.
class RotaryDialAngularTracker {
  RotaryDialAngularTracker({
    required double initialNormalized,
    this.travelSweepRadians = 300.0 * math.pi / 180.0,
    this.deadZoneFraction = 0.15,
    this.maxDeltaRadiansPerFrame = 0.5,
  }) : _normalized = initialNormalized.clamp(0.0, 1.0);

  final double travelSweepRadians;
  final double deadZoneFraction;
  final double maxDeltaRadiansPerFrame;

  double _normalized;
  double? _previousAngle;

  double get normalized => _normalized;
  double? get previousAngle => _previousAngle;

  /// Normalizes a raw angular difference to the shortest path in `[-π, +π]`.
  static double normalizeDelta(double delta) {
    var d = delta;
    while (d > math.pi) {
      d -= 2.0 * math.pi;
    }
    while (d < -math.pi) {
      d += 2.0 * math.pi;
    }
    return d;
  }

  /// Anchors tracking on touch-down (`onPanStart`).
  void begin({
    required double initialNormalized,
    required Offset center,
    required Offset position,
    required double radius,
  }) {
    _normalized = initialNormalized.clamp(0.0, 1.0);
    final dx = position.dx - center.dx;
    final dy = position.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < radius * deadZoneFraction) {
      _previousAngle = null;
    } else {
      _previousAngle = math.atan2(dy, dx);
    }
  }

  /// Processes one pointer move frame (`onPanUpdate`).
  /// Returns the updated normalized value in `[0.0, 1.0]`, or `null` if the
  /// frame was ignored (inside dead-zone, anchor frame, or no change).
  double? update({
    required Offset center,
    required Offset position,
    required double radius,
  }) {
    final dx = position.dx - center.dx;
    final dy = position.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < radius * deadZoneFraction) {
      // Clear anchor inside dead-zone so crossing the center never causes a
      // 180-degree flip when exiting on the opposite side.
      _previousAngle = null;
      return null;
    }

    final currentAngle = math.atan2(dy, dx);
    final prev = _previousAngle;
    if (prev == null) {
      _previousAngle = currentAngle;
      return null;
    }

    final rawDelta = currentAngle - prev;
    final shortestDelta = normalizeDelta(rawDelta);
    final clampedDelta = shortestDelta.clamp(
      -maxDeltaRadiansPerFrame,
      maxDeltaRadiansPerFrame,
    );

    _previousAngle = currentAngle;

    if (clampedDelta == 0.0 || travelSweepRadians <= 0.0) return null;
    final next =
        (_normalized + clampedDelta / travelSweepRadians).clamp(0.0, 1.0);
    if (next == _normalized) return null;
    _normalized = next;
    return _normalized;
  }

  void end() {
    _previousAngle = null;
  }
}

class _EqualizerArcRotaryDialState extends State<_EqualizerArcRotaryDial> {
  static const double _dialDimension = 84.0;
  static const Duration _holdFocusDelay = Duration(milliseconds: 140);

  final GlobalKey _dialKey = GlobalKey();
  late final RotaryDialAngularTracker _tracker = RotaryDialAngularTracker(
    initialNormalized: _toNormalized(widget.valueDb),
  );

  double get _minDb => widget.minDb;
  double get _maxDb => widget.maxDb;
  double get _spanDb => _maxDb - _minDb;

  double _activeVal = 0.0;
  bool _dragging = false;
  StudioScrollLockController? _heldScrollLock;

  double _toNormalized(double db) {
    if (_spanDb <= 0.0) return 0.0;
    return ((db - _minDb) / _spanDb).clamp(0.0, 1.0);
  }

  double _fromNormalized(double norm) =>
      (_minDb + norm.clamp(0.0, 1.0) * _spanDb).clamp(_minDb, _maxDb);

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
    _lockScroll();
    _activeVal = widget.valueDb;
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

  double get _gainDb => (_activeVal * 10).round() / 10;

  void _updateHold(Offset globalPosition) {
    if (!_dragging) return;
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

    // Keep smooth sub-0.1 dB needle tracking while emitting 0.1 dB audio steps.
    final previousDb = _gainDb;
    setState(() => _activeVal = next);
    final db = _gainDb;
    if (db == previousDb) return;
    if (db == _minDb || db == _maxDb) HapticFeedback.selectionClick();
    widget.onChanged(db);
  }

  void _endDrag() {
    _tracker.end();
    _unlockScroll();
    if (_dragging) setState(() => _dragging = false);
  }

  @override
  void dispose() {
    _unlockScroll();
    super.dispose();
  }

  void _openNumericInput() {
    HapticFeedback.selectionClick();
    final db = widget.valueDb;
    final txt = db.abs() < 0.05
        ? '0.0 dB'
        : '${db > 0 ? '+' : ''}${db.toStringAsFixed(1)} dB';
    showStudioParamInputDialog(
      context: context,
      label: widget.label,
      valueText: txt,
      value: db,
      min: _minDb,
      max: _maxDb,
      defaultValue: 0.0,
      accent: widget.arcColor,
      onChanged: widget.onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final liveDb = _dragging ? _gainDb : widget.valueDb;
    final pctText = StudioRotaryKnob.formatPercent(
      value: liveDb,
      min: _minDb,
      max: _maxDb,
      defaultValue: 0.0,
      bipolar: true,
    );
    final dbText = liveDb.abs() < 0.05
        ? '0.0 dB'
        : '${liveDb > 0 ? '+' : ''}${liveDb.toStringAsFixed(1)} dB';
    final isActive = liveDb.abs() >= 0.05;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AnimatedScale(
            scale: _dragging ? 1.06 : 1.0,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOutCubic,
            child: SizedBox.square(
              key: _dialKey,
              dimension: _dialDimension,
              child: CustomPaint(
                painter: _EqualizerArcDialPainter(
                  valueDb: _dragging ? _activeVal : liveDb,
                  minDb: _minDb,
                  maxDb: _maxDb,
                  arcColor: widget.arcColor,
                  isDark: widget.isDark,
                  dragging: _dragging,
                  enabled: widget.enabled,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _openNumericInput,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: widget.fg,
                          fontSize: 12.6,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      pctText,
                      maxLines: 1,
                      style: SkiftTheme.mono(
                        color: isActive ? widget.arcColor : widget.muted,
                        size: 11.6,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  dbText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SkiftTheme.mono(
                    color: widget.muted.withAlpha(185),
                    size: 9.4,
                    weight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        // Hold-to-focus (140 ms) prevents accidental tweaks while scrolling or
        // tapping; once held, locks page scrolling and tracks circular arcs.
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            duration: _holdFocusDelay,
            debugOwner: this,
          ),
          (lp) {
            lp.onLongPressStart = (d) => _startHold(d.globalPosition);
            lp.onLongPressMoveUpdate = (d) => _updateHold(d.globalPosition);
            lp.onLongPressCancel = _endDrag;
            lp.onLongPressEnd = (_) => _endDrag();
          },
        ),
        DoubleTapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
          () => DoubleTapGestureRecognizer(debugOwner: this),
          (tap) {
            tap.onDoubleTap = () {
              HapticFeedback.mediumImpact();
              widget.onReset();
            };
          },
        ),
      },
      child: content,
    );
  }
}

class _EqualizerArcDialPainter extends CustomPainter {
  const _EqualizerArcDialPainter({
    required this.valueDb,
    required this.minDb,
    required this.maxDb,
    required this.arcColor,
    required this.isDark,
    required this.dragging,
    required this.enabled,
  });

  final double valueDb;
  final double minDb;
  final double maxDb;
  final Color arcColor;
  final bool isDark;
  final bool dragging;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final outerR = math.min(size.width, size.height) * 0.5 - 3.0;
    final knobR = outerR - 4.5;

    // 270° rotary travel: 7:30 o'clock (135°) -> 12:00 (-90° / 270°) -> 4:30 o'clock (405°)
    const startAngle = 135.0 * math.pi / 180.0;
    const totalSweep = 270.0 * math.pi / 180.0;
    const zeroAngle = 270.0 * math.pi / 180.0; // 12 o'clock center detent
    final norm = ((valueDb - minDb) / (maxDb - minDb)).clamp(0.0, 1.0);
    final needleAngle = startAngle + norm * totalSweep;

    final arcRect = Rect.fromCircle(center: center, radius: outerR);

    // 1. Subtle background arc track
    canvas.drawArc(
      arcRect,
      startAngle,
      totalSweep,
      false,
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(24)
            : SoundLabMinimalPalette.lightHairline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );

    // 2. Glowing colored progress arc sweeping from 7:30 (unipolar) or center (bipolar) to indicator
    final originAngle = minDb < 0.0 ? zeroAngle : startAngle;
    final deltaSweep = needleAngle - originAngle;
    if (deltaSweep.abs() > 0.01) {
      // Soft outer bloom
      canvas.drawArc(
        arcRect,
        originAngle,
        deltaSweep,
        false,
        Paint()
          ..color = arcColor.withAlpha(
            isDark ? (dragging ? 125 : 85) : (dragging ? 72 : 44),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = dragging ? 6.5 : 5.2
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2),
      );
      // Crisp core glowing arc
      canvas.drawArc(
        arcRect,
        originAngle,
        deltaSweep,
        false,
        Paint()
          ..color = arcColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round,
      );
    }

    // 3. Matte circular knob body with machined rim
    canvas.drawCircle(
      center,
      knobR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.28, -0.32),
          radius: 1.05,
          colors: isDark
              ? const [Color(0xFF282A30), Color(0xFF17181C)]
              : const [Color(0xFFE9E6DF), Color(0xFFD8D4CB)],
        ).createShader(Rect.fromCircle(center: center, radius: knobR)),
    );
    canvas.drawCircle(
      center,
      knobR,
      Paint()
        ..color = dragging
            ? arcColor.withAlpha(185)
            : (isDark
                ? Colors.white.withAlpha(32)
                : const Color(0xFFB8B3A8))
        ..style = PaintingStyle.stroke
        ..strokeWidth = dragging ? 1.35 : 0.95,
    );

    // 4. Crisp radial indicator notch inside dial edge (signature look)
    final pInner = Offset(
      center.dx + math.cos(needleAngle) * (knobR - 12.5),
      center.dy + math.sin(needleAngle) * (knobR - 12.5),
    );
    final pOuter = Offset(
      center.dx + math.cos(needleAngle) * (knobR - 4.0),
      center.dy + math.sin(needleAngle) * (knobR - 4.0),
    );
    canvas.drawLine(
      pInner,
      pOuter,
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(238)
            : SoundLabMinimalPalette.lightInk
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _EqualizerArcDialPainter old) {
    return old.valueDb != valueDb ||
        old.arcColor != arcColor ||
        old.isDark != isDark ||
        old.dragging != dragging ||
        old.enabled != enabled;
  }
}
