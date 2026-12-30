import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/audio_output_service.dart';
import '../../../core/audio/sound_lab_telemetry.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import 'native_eq_response_painter.dart';
import 'sound_lab_minimal_widgets.dart';
import 'studio_fx_controls.dart';

class LabControls extends StatelessWidget {
  const LabControls({
    required this.fx,
    required this.ctrl,
    required this.accent,
    super.key,
  });
  final AudioFxState fx;
  final AudioFxNotifier ctrl;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final o = fx.lab;
    final peq = fx.eqMode == EqMode.parametric;
    final save = ctrl.setLabOptions;
    final lab = SoundLabSession.of(context);
    Widget segment(
      String key,
      bool value,
      String off,
      String on,
      ValueChanged<bool> select,
    ) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SoundLabCapsuleSegment<bool>(
            key: Key(key),
            items: const [false, true],
            selected: value,
            labelOf: (v) => v ? on : off,
            onSelected: select,
          ),
        );
    Widget toggle(
      String key,
      String label,
      bool value,
      ValueChanged<bool> onChanged,
    ) =>
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Switch.adaptive(key: Key(key), value: value, onChanged: onChanged),
          ],
        );
    Widget frequency(
      String name,
      double hz,
      double min,
      double max,
      ValueChanged<double> change,
    ) =>
        StudioPrecisionFader(
          label: name,
          valueText: '${hz.round()} Hz',
          min: min,
          max: max,
          value: hz,
          defaultValue: name == 'First band'
              ? 31.0.clamp(min, max)
              : 16000.0.clamp(min, max),
          accent: accent,
          compact: true,
          onChanged: (v) => change(v.roundToDouble()),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: SoundLabMinimalPalette.capsuleFill(context),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          if (!peq) ...[
            toggle(
              'lab_custom',
              'Custom band layout',
              o.graphicCustom,
              (v) => ctrl.setGraphicBandCount(fx.graphicBandCount, custom: v),
            ),
            if (o.graphicCustom) ...[
              Row(
                children: [
                  const Expanded(child: Text('Graphic bands')),
                  DropdownButton<int>(
                    key: const Key('lab_graphic_count'),
                    value: fx.graphicBandCount,
                    items: [
                      for (int i = 5; i <= 32; i++)
                        DropdownMenuItem(value: i, child: Text('$i')),
                    ],
                    onChanged: (n) {
                      if (n != null) ctrl.setGraphicBandCount(n, custom: true);
                    },
                  ),
                ],
              ),
              frequency(
                'First band',
                o.graphicStartHz,
                20,
                math.min(5000.0, o.graphicEndHz - 1),
                (v) => save(o.copyWith(graphicStartHz: v)),
              ),
              frequency(
                'Last band',
                o.graphicEndHz,
                math.max(5001.0, o.graphicStartHz + 1),
                24000,
                (v) => save(o.copyWith(graphicEndHz: v)),
              ),
            ],
          ],
          toggle(
            'lab_smooth',
            'Smooth Tone / EQ Gains',
            o.dspBorderGain,
            (v) => save(o.copyWith(dspBorderGain: v)),
          ),
          toggle(
            'lab_dvc',
            'Direct Volume Control (DVC)',
            o.dvcEnabled,
            (v) => save(o.copyWith(dvcEnabled: v)),
          ),
          if (o.dvcEnabled)
            ValueListenableBuilder<BluetoothVolume?>(
              valueListenable: lab.bluetooth,
              builder: (context, route, _) {
                if (route == null) return const SizedBox.shrink();
                return toggle(
                  'lab_separate_bluetooth_volume',
                  'Separate Bluetooth volume',
                  route.independent,
                  (enabled) async {
                    if (enabled) {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialog) => AlertDialog(
                          title: const Text('Are the volume controls separate?'),
                          content: const Text(
                            'Lower the volume first. Only enable this if your '
                            'phone and Bluetooth device have independent volume '
                            'controls. Synced controls can cause loud distortion. '
                            'This resets when you disconnect.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialog, false),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(dialog, true),
                              child: const Text('Enable for this connection'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true || !context.mounted) return;
                    }
                    final ok = await lab.setIndependentVolume(route.port, enabled);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        const SnackBar(content: Text('Check the Bluetooth connection and try again.')),
                      );
                    }
                  },
                );
              },
            ),
          if (!o.dvcEnabled)
            StudioPrecisionFader(
              key: const Key('lab_no_dvc_headroom'),
              label: 'No-DVC Headroom',
              valueText: '${o.noDvcHeadroomDb.toStringAsFixed(1)} dB',
              min: -24.0,
              max: 0.0,
              value: o.noDvcHeadroomDb,
              defaultValue: -6.0,
              accent: accent,
              compact: true,
              onChanged: (v) =>
                  save(o.copyWith(noDvcHeadroomDb: (v * 10.0).round() / 10.0)),
            ),
          StatefulBuilder(
            builder: (context, refresh) {
              return toggle(
                'lab_spectrum',
                'Live spectrum',
                lab.showSpectrum,
                (v) => refresh(() => lab.showSpectrum = v),
              );
            },
          ),
          toggle(
            'lab_dither',
            'TPDF dither · PCM16 only',
            o.ditherEnabled,
            (v) => save(o.copyWith(ditherEnabled: v)),
          ),
          if (fx.limiterEnabled) ...[
            segment(
              'lab_peak_mode',
              fx.limiterThresholdDb == 0,
              '−0.1 dBFS',
              '0 dB peak',
              (v) => ctrl.setLimiterThresholdDb(v ? 0 : -0.1),
            ),
            toggle(
              'lab_scaled_limiter',
              'Scaled limiter threshold',
              o.scaledLimiterThreshold,
              (v) => save(o.copyWith(scaledLimiterThreshold: v)),
            ),
          ],
        ],
      ),
    );
  }
}

class LabAssignments extends ConsumerWidget {
  const LabAssignments({required this.device, required this.accent, super.key});
  final AudioOutputDevice device;
  final Color accent;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctrl = ref.read(audioFxProvider.notifier);
    final song =
        ref.watch(audioControllerProvider.select((p) => p.currentTrack?.id));
    final specific = device.kind == AudioOutputDeviceKind.usb ||
        device.kind == AudioOutputDeviceKind.bluetooth;
    Widget action(String name, Future<void> Function()? assign) => TextButton(
          onPressed: assign,
          style: TextButton.styleFrom(
            foregroundColor: accent,
            visualDensity: VisualDensity.compact,
          ),
          child: Text(name, style: const TextStyle(fontSize: 12)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder<LabReadout?>(
          valueListenable: SoundLabSession.of(context).readout,
          builder: (context, m, _) => Text(
            '${device.name}  ·  ${m?.tier ?? 'Global'}',
            key: const Key('lab_route_tier'),
            style: TextStyle(
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Wrap(
          children: [
            action('Save global', () => ctrl.saveGlobalDefault()),
            action(
              'Output type',
              () => ctrl.assignCurrentEqToOutputType(device.kind),
            ),
            if (specific)
              action('This device', () => ctrl.assignCurrentEqToDevice(device)),
            action(
              'This song',
              song == null ? null : () => ctrl.assignCurrentEqToSong(song),
            ),
          ],
        ),
        if (ctrl.hasManualEdits) ...[
          const Text(
            'Manual tuning stays active until you assign it or discard it.',
          ),
          action('Discard edits and resume', ctrl.resumeAutoAssignment),
        ],
      ],
    );
  }
}

class NativeGraphicEditor extends StatefulWidget {
  const NativeGraphicEditor({
    required this.fx,
    required this.ctrl,
    required this.accent,
    super.key,
  });
  final AudioFxState fx;
  final AudioFxNotifier ctrl;
  final Color accent;
  @override
  State<NativeGraphicEditor> createState() => _GraphicState();
}

class _GraphicState extends State<NativeGraphicEditor> {
  StudioScrollLockController? lock;
  int? pointer;
  int? activeBand;
  void release() {
    pointer = null;
    activeBand = null;
    lock?.release();
    lock = null;
  }

  @override
  void dispose() {
    release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          final rect = EqPlot.bounds(Size(c.maxWidth, 176));
          final centers = widget.fx.graphicCenters;
          void change(Offset p) {
            var index = -1;
            var distance = double.infinity;
            for (var i = 0; i < centers.length; i++) {
              if (centers[i] > 20000) continue;
              final d = (EqPlot.x(rect, centers[i]) - p.dx).abs();
              if (d < distance) {
                distance = d;
                index = i;
              }
            }
            if (index < 0) return;
            activeBand ??= index;
            widget.ctrl.setGraphicBand(
              activeBand!,
              EqPlot.gain(rect, p.dy).clamp(-15.0, 15.0),
            );
          }

          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (d) {
              if (pointer != null) return;
              pointer = d.pointer;
              lock = StudioScrollLockScope.maybeOf(context);
              lock?.acquire();
            },
            onPointerMove: (d) {
              if (d.pointer == pointer) change(d.localPosition);
            },
            onPointerCancel: (d) {
              if (d.pointer == pointer) release();
            },
            onPointerUp: (d) {
              if (d.pointer == pointer) release();
            },
            child: SizedBox(
              width: c.maxWidth,
              height: 176,
              child: NativeEqGraph(accent: widget.accent, nodes: true),
            ),
          );
        },
      );
}
