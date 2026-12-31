import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart';
import '../../../shared/widgets/expressive_settings_controls.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';

class AudioShortcuts extends ConsumerWidget {
  const AudioShortcuts({required this.onSound, super.key});
  final VoidCallback onSound;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fx = ref.watch(audioFxProvider);
    final dark = MinxPalette.isDark(context);
    final accent = MinxPalette.expressivePrimary(context);
    final mint = Color(dark ? 0xff8ee2d2 : 0xff006859);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(builder: (context, box) {
      final stacked = box.maxWidth < 310 * scale;
      Widget action(String id, String title, String value, Color ink,
          IconData icon, VoidCallback tap,
          {bool cycle = false}) {
        return Semantics(
          button: true,
          hint: cycle ? 'Cycle stream quality' : null,
          child: Material(
            color: Color.alphaBlend(ink.withValues(alpha: dark ? .18 : .11),
                MinxPalette.groupedSurface(context)),
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              key: Key(id),
              onTap: tap,
              child: Stack(children: [
                PositionedDirectional(
                    end: 0,
                    top: 0,
                    width: 106,
                    height: 64,
                    child: CustomPaint(painter: _Signal(ink, cycle))),
                Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, color: ink, size: 25),
                        const SizedBox(height: 14),
                        Text(title,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: MinxPalette.label(context))),
                        const SizedBox(height: 3),
                        Row(children: [
                          Expanded(
                              child: Text(value,
                                  style: TextStyle(
                                      color: ink,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14))),
                          Icon(
                              cycle
                                  ? Icons.sync_rounded
                                  : Icons.chevron_right_rounded,
                              size: 19,
                              color: ink),
                        ]),
                      ]),
                ),
              ]),
            ),
          ),
        );
      }

      final effects = action('profile_stat_effect_tile', 'Sound Effects',
          fx.effectStatusLabel, accent, Icons.graphic_eq_rounded, onSound);
      final quality = action(
          'profile_stat_quality_tile',
          'Quality',
          fx.quality.shortLabel,
          mint,
          Icons.high_quality_rounded,
          () => ref.read(audioFxProvider.notifier).cycleQuality(),
          cycle: true);
      if (stacked) return Column(spacing: 10, children: [effects, quality]);
      return IntrinsicHeight(
          child: Row(
              spacing: 10,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [Expanded(child: effects), Expanded(child: quality)]));
    });
  }
}

class _Signal extends CustomPainter {
  const _Signal(this.color, this.bars);
  final Color color;
  final bool bars;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 13; i++) {
      pen.color = color.withValues(alpha: .09 + .022 * i);
      if (bars) {
        pen.strokeWidth = 4;
        final x = size.width - 90 + i * 7.5;
        final h = 2 + (4 + i) * (1 + math.sin(i * .98)) * .78;
        canvas.drawLine(Offset(x, 27 - h), Offset(x, 27 + h), pen);
      } else {
        pen.strokeWidth = 1.25;
        canvas.drawPath(
            Path()
              ..moveTo(8, 28 + i * 1.6)
              ..cubicTo(46, 40 - i * 5, 60, 72 - i * 3, size.width, 4 + i * 3),
            pen);
      }
    }
  }

  @override
  bool shouldRepaint(_Signal old) => old.color != color || old.bars != bars;
}

class SettingsDestinations extends StatelessWidget {
  const SettingsDestinations(
      {required this.big, required this.rows, super.key});

  final bool big;
  final List<MinxGroupedRow> rows;

  @override
  Widget build(BuildContext context) {
    if (!big) return ExpressiveSettingsGroup(children: rows);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(builder: (context, box) {
      final pair = box.maxWidth >= 310 * scale;
      Widget card(MinxGroupedRow row) {
        final accent = row.iconColor ?? MinxPalette.expressivePrimary(context);
        return Material(
          key: row.key,
          color: Color.alphaBlend(
            accent.withValues(alpha: .13),
            MinxPalette.groupedSurface(context),
          ),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: row.onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(row.icon, color: accent, size: 32),
                    const Spacer(),
                    Icon(Icons.chevron_right_rounded, color: accent),
                  ]),
                  const SizedBox(height: 20),
                  Text(row.title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: MinxPalette.label(context),
                      )),
                  if (row.subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(row.subtitle!,
                        style: TextStyle(
                          fontSize: 13,
                          color: MinxPalette.secondaryLabel(context),
                        )),
                  ],
                ],
              ),
            ),
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          for (var i = 0; i < rows.length; i += pair ? 2 : 1)
            if (pair && i + 1 < rows.length)
              IntrinsicHeight(
                  child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Expanded(child: card(rows[i])),
                  Expanded(child: card(rows[i + 1])),
                ],
              ))
            else
              card(rows[i]),
        ],
      );
    });
  }
}
