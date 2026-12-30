import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/audio_engine_ffi.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';

/// RME DigiCheck-style Live Audio Forensics card:
/// - 24-bit live LED bit-activity bar + Effective Bit Depth + Fake-24-bit warning
/// - 4x ITU-R BS.1770-4 True-Peak (dBTP) & Intersample Peak (ISP) clip counter
/// - EBU R128 Short-Term LUFS (3 s) & Live Dynamic Range (DR / PLR)
/// - Decoded-to-Wire CRC32 bit-integrity proof (when Direct USB exact path runs)
class SignalPathLiveForensicsCard extends StatelessWidget {
  const SignalPathLiveForensicsCard({
    super.key,
    required this.telemetry,
    required this.accent,
    required this.isDark,
  });

  final AudioEngineTelemetry telemetry;
  final Color accent;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final hasData = telemetry.forensicAnalyzedFrames > 0 ||
        telemetry.forensicWireFrames > 0;
    if (!hasData) return const SizedBox.shrink();

    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(155) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    final fill =
        isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9);
    final amber =
        isDark ? const Color(0xFFFFB86B) : const Color(0xFFB45309);
    final coral =
        isDark ? const Color(0xFFFF7A8B) : const Color(0xFFDC2626);

    final containerBits = telemetry.forensicContainerBits > 0
        ? telemetry.forensicContainerBits
        : telemetry.sourceBitDepth;
    final effectiveBits = telemetry.forensicEffectiveBits > 0
        ? telemetry.forensicEffectiveBits
        : containerBits;
    final fake24 = telemetry.forensicZeroPaddedBitDepth;
    final tp = telemetry.forensicTruePeakDbtp;
    final isp = telemetry.forensicIntersamplePeaks;
    final lufs = telemetry.forensicShortTermLufs;
    final dr = telemetry.forensicDynamicRangeDb;

    return Container(
      key: const Key('signal_path_live_forensics_card'),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: fill,
        border: Border.all(
          color: fake24 ? amber.withAlpha(120) : hairline,
          width: 0.75,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'LIVE AUDIO FORENSICS',
                  style: SkiftTheme.mono(
                    color: muted,
                    size: 9.0,
                    weight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
                decoration: BoxDecoration(
                  color: (fake24 ? amber : accent).withAlpha(28),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: (fake24 ? amber : accent).withAlpha(90),
                    width: 0.65,
                  ),
                ),
                child: Text(
                  fake24
                      ? 'ZERO-PADDED $effectiveBits-IN-$containerBits'
                      : '$effectiveBits-BIT ACTIVE',
                  style: SkiftTheme.mono(
                    color: fake24 ? amber : accent,
                    size: 8.4,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 24-LED Bit Activity Bar (bit 23 MSB left -> bit 0 LSB right)
          Row(
            children: List<Widget>.generate(24, (idx) {
              final bitIndex = 23 - idx;
              final active =
                  (telemetry.forensicBitActivityMask & (1 << bitIndex)) != 0;
              final inContainer = bitIndex >= (24 - containerBits.clamp(8, 24));
              final ledColor = active
                  ? (bitIndex < 8 ? accent : accent.withAlpha(220))
                  : (inContainer
                      ? fg.withAlpha(isDark ? 28 : 22)
                      : fg.withAlpha(isDark ? 12 : 10));
              return Expanded(
                child: Container(
                  height: 7,
                  margin: EdgeInsets.only(right: idx == 23 ? 0 : 1.5),
                  decoration: BoxDecoration(
                    color: ledColor,
                    borderRadius: BorderRadius.circular(1.8),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'MSB 24',
                style: SkiftTheme.mono(color: muted, size: 7.8),
              ),
              Text(
                '16-BIT',
                style: SkiftTheme.mono(color: muted, size: 7.8),
              ),
              Text(
                'LSB 1',
                style: SkiftTheme.mono(color: muted, size: 7.8),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              _ForensicMetricCell(
                label: 'TRUE PEAK',
                value: tp <= -100.0
                    ? '—'
                    : '${tp >= 0 ? '+' : ''}${tp.toStringAsFixed(1)} dBTP',
                color: tp > 0.0 ? coral : fg,
                muted: muted,
              ),
              _ForensicMetricCell(
                label: 'ISP CLIPS',
                value: '$isp',
                color: isp > 0 ? amber : accent,
                muted: muted,
              ),
              _ForensicMetricCell(
                label: 'EBU LUFS',
                value: lufs <= -69.0 ? '—' : lufs.toStringAsFixed(1),
                color: fg,
                muted: muted,
              ),
              _ForensicMetricCell(
                label: 'LIVE DR',
                value: dr <= 0.1 ? '—' : 'DR${dr.round()}',
                color: dr >= 10.0 ? accent : (dr >= 6.0 ? fg : amber),
                muted: muted,
              ),
            ],
          ),
          if (telemetry.forensicWireFrames > 0) ...[
            const SizedBox(height: 8),
            Divider(height: 0.65, thickness: 0.65, color: hairline),
            const SizedBox(height: 7),
            Row(
              children: [
                Icon(
                  telemetry.forensicWireVerified
                      ? Icons.verified_rounded
                      : Icons.warning_amber_rounded,
                  size: 13,
                  color: telemetry.forensicWireVerified ? accent : coral,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    telemetry.forensicWireVerified
                        ? 'WIRE INTEGRITY PROVEN · CRC32 0x${telemetry.forensicWireCrc32} · 0 BIT DIFFS'
                        : 'WIRE DIFFS: ${telemetry.forensicWireBitDiffs}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: telemetry.forensicWireVerified ? accent : coral,
                      size: 8.4,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (telemetry.hardwareReplayGainActive) ...[
            const SizedBox(height: 5),
            Text(
              'HW REPLAYGAIN ACTIVE: ${telemetry.hardwareReplayGainDb >= 0 ? '+' : ''}${telemetry.hardwareReplayGainDb.toStringAsFixed(1)} dB ON DAC ATTENUATOR (ZERO PCM SCALING)',
              style: SkiftTheme.mono(
                color: accent,
                size: 8.2,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ForensicMetricCell extends StatelessWidget {
  const _ForensicMetricCell({
    required this.label,
    required this.value,
    required this.color,
    required this.muted,
  });

  final String label;
  final String value;
  final Color color;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: SkiftTheme.mono(color: muted, size: 7.5, weight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SkiftTheme.mono(color: color, size: 10.2, weight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Live Async USB Clock Drift (ppm) Sparkline + Collapsible "USB X-Ray" Hardware Inspector.
class SignalPathUsbXrayCard extends StatefulWidget {
  const SignalPathUsbXrayCard({
    super.key,
    required this.telemetry,
    required this.accent,
    required this.isDark,
  });

  final AudioEngineTelemetry telemetry;
  final Color accent;
  final bool isDark;

  @override
  State<SignalPathUsbXrayCard> createState() => _SignalPathUsbXrayCardState();
}

class _SignalPathUsbXrayCardState extends State<SignalPathUsbXrayCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.telemetry;
    if (t.outputMode != AudioOutputMode.usbDirect ||
        (t.usbXray == null && t.feedbackPpmHistory.isEmpty)) {
      return const SizedBox.shrink();
    }

    final fg = widget.isDark ? Colors.white : const Color(0xFF0E1015);
    final muted = widget.isDark
        ? Colors.white.withAlpha(155)
        : const Color(0xFF565863);
    final hairline = widget.isDark
        ? Colors.white.withAlpha(24)
        : Colors.black.withAlpha(18);
    final fill = widget.isDark
        ? Colors.white.withAlpha(13)
        : Colors.black.withAlpha(9);

    final xray = t.usbXray;
    final hasAsyncGraph = t.feedbackPpmHistory.length >= 2;

    return Container(
      key: const Key('signal_path_usb_xray_card'),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: fill,
        border: Border.all(color: hairline, width: 0.75),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            key: const Key('signal_path_usb_xray_toggle'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _expanded = !_expanded);
            },
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'USB X-RAY & CLOCK TELEMETRY',
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 9.0,
                      weight: FontWeight.w700,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                Text(
                  _expanded ? 'HIDE' : 'INSPECT',
                  style: SkiftTheme.mono(
                    color: widget.accent,
                    size: 8.6,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: widget.accent,
                ),
              ],
            ),
          ),
          if (hasAsyncGraph) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'ASYNC CLOCK DRIFT',
                  style: SkiftTheme.mono(color: muted, size: 7.8),
                ),
                Text(
                  '${t.feedbackPpmCurrent >= 0 ? '+' : ''}${t.feedbackPpmCurrent.toStringAsFixed(2)} ppm · ±${t.feedbackPpmJitter.toStringAsFixed(2)} rms',
                  style: SkiftTheme.mono(
                    color: widget.accent,
                    size: 8.6,
                    weight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            SizedBox(
              height: 36,
              child: CustomPaint(
                painter: _ClockDriftSparklinePainter(
                  samples: t.feedbackPpmHistory,
                  lineColor: widget.accent,
                  gridColor: hairline,
                ),
              ),
            ),
          ],
          if (_expanded && xray != null) ...[
            const SizedBox(height: 9),
            Divider(height: 0.65, thickness: 0.65, color: hairline),
            const SizedBox(height: 8),
            _XrayRow(
              'USB Identity',
              '${xray['vendorIdHex'] ?? ''} : ${xray['productIdHex'] ?? ''} · ${xray['linkSpeed'] ?? ''}',
              fg,
              muted,
            ),
            _XrayRow(
              'Engine / Proto',
              'libusbdac ${xray['nativeLibVersion'] ?? '0.2.6'} · ${xray['uacVersion'] ?? ''}',
              fg,
              muted,
            ),
            _XrayRow(
              'Active Endpoint',
              'IF#${xray['activeInterface'] ?? 0} Alt#${xray['activeAltSetting'] ?? 0} · EP ${xray['activeEndpointHex'] ?? ''} · ${xray['activeValidBits'] ?? 0}/${xray['activeSubslotBits'] ?? 0}-bit · ${xray['activeServiceIntervalUs'] ?? 0} µs',
              fg,
              muted,
            ),
            _XrayRow(
              'Clock & Sync',
              'Clock #${xray['activeClockSourceId'] ?? 0} (${xray['activeClockResolution'] ?? ''}) · ${xray['activeSyncType'] ?? ''}',
              fg,
              muted,
            ),
            if (xray['pcmSampleRates'] is List &&
                (xray['pcmSampleRates'] as List).isNotEmpty)
              _XrayRow(
                'PCM Rates',
                (xray['pcmSampleRates'] as List)
                    .whereType<num>()
                    .map((r) => formatSampleRateKhz(r.toInt()))
                    .join(', '),
                fg,
                muted,
              ),
            _XrayRow(
              'DSD Support',
              xray['supportsNativeDsd'] == true
                  ? 'Native DSD (${(xray['nativeDsdBitRates'] as List? ?? const []).length} rates)${xray['supportsDop'] == true ? ' + DoP' : ''}'
                  : (xray['supportsDop'] == true ? 'DoP only' : 'PCM only'),
              fg,
              muted,
            ),
            _XrayRow(
              'HW Volume Unit',
              xray['hasHardwareVolume'] == true
                  ? '${(xray['volumeMinDb'] as num?)?.toStringAsFixed(1) ?? '?'} .. ${(xray['volumeMaxDb'] as num?)?.toStringAsFixed(1) ?? '?'} dB (step ${(xray['volumeStepDb'] as num?)?.toStringAsFixed(2) ?? '?'} dB)'
                  : 'None (safe app vol / Fixed 100%)',
              fg,
              muted,
            ),
            _XrayRow(
              'URB Turnaround',
              'Queue ${xray['transferQueueDepth'] ?? 0} · last ${xray['lastTurnaroundUs'] ?? 0} µs · max ${xray['maxTurnaroundUs'] ?? 0} µs',
              fg,
              muted,
            ),
          ],
        ],
      ),
    );
  }
}

class _XrayRow extends StatelessWidget {
  const _XrayRow(this.label, this.value, this.fg, this.muted);

  final String label;
  final String value;
  final Color fg;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: SkiftTheme.mono(color: muted, size: 8.4),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: SkiftTheme.mono(
                color: fg.withAlpha(230),
                size: 8.4,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClockDriftSparklinePainter extends CustomPainter {
  const _ClockDriftSparklinePainter({
    required this.samples,
    required this.lineColor,
    required this.gridColor,
  });

  final List<double> samples;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) return;
    final midY = size.height * 0.5;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);

    var maxAbs = 2.0;
    for (final s in samples) {
      maxAbs = math.max(maxAbs, s.abs());
    }
    maxAbs *= 1.15;

    final path = Path();
    final stepX = size.width / (samples.length - 1);
    for (var i = 0; i < samples.length; i++) {
      final x = i * stepX;
      final norm = (samples[i] / maxAbs).clamp(-1.0, 1.0);
      final y = midY - norm * (size.height * 0.42);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final stroke = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _ClockDriftSparklinePainter old) =>
      old.samples != samples || old.lineColor != lineColor;
}

/// Collapsible Audiophile Pro Engine drawer exposing Per-DAC Profile toggles
/// (`Keep DAC Parked`, `HW ReplayGain`, `DSD Mode`), Mini-HQPlayer Oversampling,
/// Resampler Filter, Shibata Dither, PCM->DSD SDM, DSD LPF/Gain, and 64-bit DSP.
class SignalPathAudiophileEngineCard extends StatefulWidget {
  const SignalPathAudiophileEngineCard({
    super.key,
    required this.telemetry,
    required this.controller,
    required this.fx,
    required this.fxController,
    required this.accent,
    required this.isDark,
  });

  final AudioEngineTelemetry telemetry;
  final AudioEngineController controller;
  final AudioFxState fx;
  final AudioFxNotifier fxController;
  final Color accent;
  final bool isDark;

  @override
  State<SignalPathAudiophileEngineCard> createState() =>
      _SignalPathAudiophileEngineCardState();
}

class _SignalPathAudiophileEngineCardState
    extends State<SignalPathAudiophileEngineCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.telemetry;
    final ctrl = widget.controller;
    final fg = widget.isDark ? Colors.white : const Color(0xFF0E1015);
    final muted = widget.isDark
        ? Colors.white.withAlpha(155)
        : const Color(0xFF565863);
    final hairline = widget.isDark
        ? Colors.white.withAlpha(24)
        : Colors.black.withAlpha(18);
    final fill = widget.isDark
        ? Colors.white.withAlpha(13)
        : Colors.black.withAlpha(9);

    return Container(
      key: const Key('signal_path_audiophile_pro_card'),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: fill,
        border: Border.all(color: hairline, width: 0.75),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            key: const Key('signal_path_audiophile_pro_toggle'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _expanded = !_expanded);
            },
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'AUDIOPHILE ENGINE & DAC PROFILE',
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 9.0,
                      weight: FontWeight.w700,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                Text(
                  _expanded ? 'HIDE' : 'PRO',
                  style: SkiftTheme.mono(
                    color: widget.accent,
                    size: 8.6,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: widget.accent,
                ),
              ],
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 10),
            Divider(height: 0.65, thickness: 0.65, color: hairline),
            _ProSwitchRow(
              title: 'Keep DAC Parked',
              subtitle: 'Eliminates relay clicks between tracks (saved per DAC)',
              value: t.keepDacParked,
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onChanged: ctrl.setKeepDacParked,
            ),
            _ProSwitchRow(
              title: 'Bit-Perfect HW ReplayGain',
              subtitle: 'Offloads loudness dB to UAC hardware attenuator (0 PCM math)',
              value: t.hardwareReplayGainEnabled,
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onChanged: ctrl.setHardwareReplayGainEnabled,
            ),
            _ProSwitchRow(
              title: '64-Bit Double DSP Bus',
              subtitle:
                  'IEEE-754 64-bit EQ/BS2B precision (turn off Limiter for pure 64-bit)',
              value: t.dsp64BitPrecision,
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onChanged: (v) => ctrl.setOversamplingOptions(dsp64Bit: v),
            ),
            _ProSwitchRow(
              title: 'Auto ISP-Safe Headroom (-3 dB)',
              subtitle:
                  'Prevents intersample-peak DAC clipping on hot masters (normal path)',
              value: widget.fx.autoIspHeadroom,
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onChanged: widget.fxController.setAutoIspHeadroom,
            ),
            Divider(height: 0.65, thickness: 0.65, color: hairline),
            const SizedBox(height: 8),
            _ProChipGroup(
              label: 'BS2B HEADPHONE CROSSFEED PRESET (NORMAL PATH)',
              selected: widget.fx.crossfeedLevel <= 0.01
                  ? 'off'
                  : widget.fx.crossfeedPreset,
              options: const [
                ('off', 'Off'),
                ('default', 'Bauer'),
                ('cmoy', 'Chu Moy'),
                ('jmeier', 'Jan Meier'),
              ],
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onSelect: (v) {
                if (v == 'off') {
                  widget.fxController.setCrossfeedLevel(0.0);
                } else {
                  widget.fxController.setCrossfeedPreset(v);
                }
              },
            ),
            const SizedBox(height: 8),
            _ProChipGroup(
              label: 'INTEGER OVERSAMPLING (NEVER CROSS-FAMILY)',
              selected: t.oversamplingMode,
              options: const [
                ('off', 'Off'),
                ('2x', '2×'),
                ('4x', '4×'),
                ('max_integer', 'Max Int'),
              ],
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onSelect: (v) => ctrl.setOversamplingOptions(mode: v),
            ),
            const SizedBox(height: 8),
            _ProChipGroup(
              label: 'RESAMPLER FILTER',
              selected: t.resamplerFilter,
              options: const [
                ('linear_phase', 'Linear'),
                ('minimum_phase', 'Min-Phase'),
                ('apodizing', 'Apodizing'),
              ],
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onSelect: (v) => ctrl.setOversamplingOptions(filter: v),
            ),
            const SizedBox(height: 8),
            _ProChipGroup(
              label: 'QUANTIZATION DITHER',
              selected: t.ditherMode,
              options: const [
                ('shibata_ns', 'Shibata NS'),
                ('tpdf', 'Flat TPDF'),
              ],
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onSelect: (v) => ctrl.setOversamplingOptions(dither: v),
            ),
            const SizedBox(height: 8),
            _ProChipGroup(
              label: 'REAL-TIME PCM → DSD (5TH-ORDER SDM)',
              selected: t.pcmToDsdMode,
              options: const [
                ('off', 'Off'),
                ('dsd64', 'DSD64'),
                ('dsd128', 'DSD128'),
              ],
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onSelect: (v) => ctrl.setOversamplingOptions(pcmToDsd: v),
            ),
            const SizedBox(height: 8),
            _ProChipGroup(
              label: 'USB DSD TRANSPORT (PER DAC)',
              selected: t.dsdPreference,
              options: const [
                ('auto', 'Auto'),
                ('native_only', 'Native'),
                ('dop_only', 'DoP'),
                ('pcm_only', 'PCM'),
              ],
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onSelect: ctrl.setDsdPreference,
            ),
            const SizedBox(height: 8),
            _ProChipGroup(
              label: 'DSD → PCM LOW-PASS CUTOFF',
              selected: '${t.dsdPcmCutoffHz}',
              options: const [
                ('24000', '24 kHz'),
                ('30000', '30 kHz'),
                ('48000', '48 kHz'),
                ('50000', '50 kHz'),
              ],
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onSelect: (v) =>
                  ctrl.setDsdPcmOptions(cutoffHz: int.tryParse(v) ?? 48000),
            ),
            const SizedBox(height: 8),
            _ProChipGroup(
              label: 'SACD DSD → PCM GAIN COMPENSATION',
              selected: '${t.dsdPcmGainDb}',
              options: const [
                ('0', '0 dB'),
                ('3', '+3 dB'),
                ('6', '+6 dB'),
              ],
              accent: widget.accent,
              fg: fg,
              muted: muted,
              onSelect: (v) =>
                  ctrl.setDsdPcmOptions(gainDb: int.tryParse(v) ?? 0),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProSwitchRow extends StatelessWidget {
  const _ProSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final Color accent;
  final Color fg;
  final Color muted;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: muted,
                    fontSize: 10.2,
                  ),
                ),
              ],
            ),
          ),
          SkiftLuxurySwitch(
            value: value,
            compact: true,
            activeColor: accent,
            semanticsLabel: title,
            onChanged: (v) {
              HapticFeedback.selectionClick();
              onChanged(v);
            },
          ),
        ],
      ),
    );
  }
}

class _ProChipGroup extends StatelessWidget {
  const _ProChipGroup({
    required this.label,
    required this.selected,
    required this.options,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.onSelect,
  });

  final String label;
  final String selected;
  final List<(String, String)> options;
  final Color accent;
  final Color fg;
  final Color muted;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: SkiftTheme.mono(
            color: muted,
            size: 7.8,
            weight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 5),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (wire, title) in options)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(wire);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: selected == wire
                        ? accent.withAlpha(36)
                        : fg.withAlpha(10),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: selected == wire
                          ? accent.withAlpha(140)
                          : fg.withAlpha(24),
                      width: 0.75,
                    ),
                  ),
                  child: Text(
                    title,
                    style: SkiftTheme.mono(
                      color: selected == wire ? accent : fg.withAlpha(190),
                      size: 9.2,
                      weight: selected == wire
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
