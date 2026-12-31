import 'dart:math' as math;
import 'settings_motion_icon.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';

bool _still(BuildContext context, WidgetRef ref) =>
    MediaQuery.disableAnimationsOf(context) ||
    ref.watch(appSettingsProvider.select((s) => s.reduceMotion));

/// The entrance only transforms its child, so rows keep their final size and
/// search can scroll directly to a setting before the animation completes.
class SettingsEntrance extends ConsumerWidget {
  const SettingsEntrance({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!context.tokens.isClassic || _still(context, ref)) return child;
    final delay = math.min(order, 6) * 48;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 480 + delay),
      child: child,
      builder: (_, time, content) {
        final t = Interval(delay / (480 + delay), 1).transform(time);
        final v = Curves.easeOutBack.transform(t);
        return Transform.translate(
          offset: Offset(0, (1 - v) * 22),
          child: Transform.scale(
            scale: .96 + .04 * v,
            child: Opacity(
                opacity: Curves.easeOutCubic.transform(t), child: content),
          ),
        );
      },
    );
  }
}

class ClassicSettingCard extends ConsumerStatefulWidget {
  const ClassicSettingCard(
      {super.key,
      required this.title,
      this.detail,
      this.badge,
      this.onTap,
      this.onChanged,
      this.value,
      this.artwork,
      this.fallbackIcon,
      this.featured = false})
      : assert((value == null) == (onChanged == null));
  final String title;
  final String? detail, badge;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onChanged;
  final bool? value;
  final bool featured;
  final String? artwork;
  final IconData? fallbackIcon;

  @override
  ConsumerState<ClassicSettingCard> createState() => _ClassicSettingCardState();
}

class _ClassicSettingCardState extends ConsumerState<ClassicSettingCard> {
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final still = _still(context, ref);
    final toggle = widget.value != null;
    final active = widget.value == true;
    final duration = still ? Duration.zero : const Duration(milliseconds: 260);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? tokens.surface : Colors.white;
    final accent = widget.featured
        ? const Color(0xffb39bff)
        : tokens.isMinimal
            ? tokens.ink
            : tokens.classicControl;
    final tint = widget.featured
        ? (dark ? 55 : 72)
        : active
            ? 26
            : 0;
    final fill = Color.alphaBlend(
        accent.withAlpha(tokens.isMinimal ? tint ~/ 3 : tint), base);
    final detail = widget.badge ?? widget.detail;
    final tap = toggle ? () => widget.onChanged!(!active) : widget.onTap;
    return AnimatedScale(
      scale: _held && !still ? 0.973 : 1,
      duration:
          still ? Duration.zero : Duration(milliseconds: _held ? 95 : 360),
      curve: _held ? Curves.easeOut : Curves.easeOutBack,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(_held && !still ? 30 : 21)),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(21),
            onTap: tap,
            onHighlightChanged: (held) {
              if (mounted) setState(() => _held = held);
            },
            splashColor: still ? Colors.transparent : accent.withAlpha(44),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.featured ? 90 : 74),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(19, 15, 16, 15),
                child: Row(children: [
                  if (widget.artwork != null && !widget.featured) ...[
                    SettingsMotionIcon(
                      key: ValueKey((widget.artwork, widget.fallbackIcon)),
                      asset: widget.artwork!,
                      fallback: widget.fallbackIcon,
                      still: still,
                      held: _held,
                      value: widget.value,
                    ),
                    const SizedBox(width: 13),
                  ],
                  Expanded(
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.title,
                          style: context.text.titleLarge?.copyWith(
                              fontSize: widget.featured ? 25 : 20,
                              height: 1.14,
                              letterSpacing: -.55,
                              fontWeight: FontWeight.w700,
                              color: tokens.ink)),
                      if (detail != null && detail.trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        AnimatedSwitcher(
                          duration: duration,
                          child: Text(detail,
                              key: ValueKey(detail),
                              style: context.text.bodyMedium?.copyWith(
                                  fontSize: 14,
                                  height: 1.32,
                                  color: Color.alphaBlend(
                                      tokens.ink.withAlpha(188), fill))),
                        ),
                      ],
                    ],
                  )),
                  const SizedBox(width: 12),
                  if (toggle)
                    SkiftLuxurySwitch(
                        value: active,
                        semanticsLabel: widget.title,
                        onChanged: widget.onChanged!)
                  else if (widget.featured)
                    SizedBox(
                        width: 74,
                        height: 44,
                        child:
                            CustomPaint(painter: _SignalPainter(0, accent, 1)))
                  else
                    AnimatedSlide(
                      offset: _held && !still
                          ? const Offset(.15, -.15)
                          : Offset.zero,
                      duration: duration,
                      child: Icon(
                          tap == null
                              ? Icons.lock_outline_rounded
                              : Icons.arrow_outward_rounded,
                          size: 21,
                          color: tokens.inkMuted),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A visual for each shortcut, redrawn only during entry and value changes.
class ClassicShortcut extends ConsumerStatefulWidget {
  const ClassicShortcut(
      {super.key,
      required this.index,
      required this.label,
      required this.value,
      required this.hint,
      required this.onTap,
      required this.stacked});
  final int index;
  final String label, value, hint;
  final VoidCallback onTap;
  final bool stacked;
  @override
  ConsumerState<ClassicShortcut> createState() => _ClassicShortcutState();
}

class _ClassicShortcutState extends ConsumerState<ClassicShortcut> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final still = _still(context, ref);
    const ink = Color(0xff211922);
    final fill = const [
      Color(0xffcfc0ff),
      Color(0xffffb780),
      Color(0xffabe5d7)
    ][widget.index];
    final duration = still ? Duration.zero : const Duration(milliseconds: 340);
    final art = SizedBox(
        height: 38,
        width: 72,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(widget.value),
          tween: Tween(begin: still ? 1 : 0, end: 1),
          duration: still
              ? Duration.zero
              : Duration(milliseconds: widget.index == 2 ? 1500 : 790),
          builder: (_, t, child) => CustomPaint(
              painter: widget.index == 2
                  ? _VinylStackPainter(ink, fill, t)
                  : _SignalPainter(widget.index, ink, t)),
        ));
    final copy = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label.toUpperCase(),
              style: context.text.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: ink.withAlpha(184),
                  fontSize: 11.5,
                  letterSpacing: .7)),
          const SizedBox(height: 3),
          AnimatedSwitcher(
            duration: duration,
            transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                    position:
                        Tween(begin: const Offset(0, .24), end: Offset.zero)
                            .animate(a),
                    child: child)),
            child: FittedBox(
                key: ValueKey(widget.value),
                fit: BoxFit.scaleDown,
                child: Text(widget.value,
                    style: context.text.titleLarge?.copyWith(
                        color: ink,
                        fontSize: 21,
                        letterSpacing: -.65,
                        fontWeight: FontWeight.w800))),
          ),
        ]);
    return Semantics(
        button: true,
        label: widget.label,
        value: widget.value,
        hint: widget.hint,
        onTap: widget.onTap,
        excludeSemantics: true,
        child: SettingsEntrance(
          order: 2 + widget.index,
          child: AnimatedScale(
            scale: _down && !still ? 0.93 : 1,
            curve: Curves.easeOutBack,
            duration: duration,
            child: Material(
              color: fill,
              borderRadius: BorderRadius.circular(23),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  onTap: widget.onTap,
                  onHighlightChanged: (v) {
                    if (mounted) setState(() => _down = v);
                  },
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 16),
                      child: widget.stacked
                          ? Row(children: [Expanded(child: copy), art])
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  Center(child: art),
                                  const SizedBox(height: 16),
                                  copy,
                                ]))),
            ),
          ),
        ));
  }
}

class _SignalPainter extends CustomPainter {
  const _SignalPainter(this.index, this.ink, this.t);
  final int index;
  final Color ink;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 72, size.height / 38);
    final p = Paint()
      ..color = ink
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 9; i++) {
      final f =
          Curves.easeOutBack.transform(((t - i * .045) / .64).clamp(0.0, 1.0));
      if (f == 0) continue;
      if (index == 0) {
        final h = [4, 9, 14, 7, 17, 12, 6, 10, 4][i] * f;
        p.strokeWidth = 4.8;
        canvas.drawLine(
            Offset(6 + 7.5 * i, 19 - h), Offset(6 + 7.5 * i, 19 + h), p);
      } else if (index == 1) {
        for (int j = 0; j <= i ~/ 2; j++) {
          canvas.drawCircle(Offset(6 + 7.5 * i, 33 - 7.0 * j), 2.45 * f, p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_SignalPainter old) =>
      old.t != t || old.ink != ink || old.index != index;
}

/// The records fan apart once as the card appears. The front record turns
/// independently so its groove highlights slow to a stop.
class _VinylStackPainter extends CustomPainter {
  const _VinylStackPainter(this.ink, this.surface, this.t);

  final Color ink, surface;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final scale = math.min(size.width / 72, size.height / 38);
    canvas.scale(scale);
    final spread = Curves.easeOutBack.transform(
      const Interval(.1, .72).transform(t),
    );
    final disc = Paint()..color = ink;
    final label = Paint()..color = surface;
    for (var i = -1; i <= 1; i++) {
      final center = Offset(i * 14 * spread, 0);
      canvas.drawCircle(center, 19, label);
      canvas.drawCircle(center, 17, disc);
    }

    canvas.translate(14 * spread, 0);
    final spin =
        const Interval(.12, 1, curve: Curves.easeInOutCubic).transform(t);
    canvas.rotate(-.16 + (spin - 1) * math.pi * 1.35);
    canvas.drawCircle(Offset.zero, 6.6, label);
    canvas.drawCircle(Offset.zero, 1.8, disc);
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.35
      ..color = surface.withAlpha(205);
    for (final angle in [-2.85, math.pi - 2.85]) {
      canvas.drawArc(const Rect.fromLTRB(-13.5, -13.5, 13.5, 13.5), angle, .96,
          false, groove);
      canvas.drawArc(const Rect.fromLTRB(-10, -10, 10, 10), angle + .2, .56,
          false, groove);
    }
  }

  @override
  bool shouldRepaint(_VinylStackPainter old) =>
      old.ink != ink || old.surface != surface || old.t != t;
}
