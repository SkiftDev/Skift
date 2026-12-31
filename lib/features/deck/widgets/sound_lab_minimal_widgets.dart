import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'classic_lab_style.dart';

import '../../../core/models/audio_fx_state.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import '../../../shared/widgets/pill_glide_indicator.dart';
import '../../shell/widgets/apple_x_dock.dart';
import 'studio_fx_controls.dart';

/// Shared pure-obsidian (dark) & warm matte stone-paper (light) studio
/// palette for Sound Lab. Light mode intentionally avoids raw `#FFFFFF` glare,
/// stark `#000000` halation, and harsh neon accents.
class SoundLabMinimalPalette {
  const SoundLabMinimalPalette._();

  static const Color activeGreen = Color(0xFF34D058);
  static const Color lightCanvas = Color(0xFFEAE7E1);
  static const Color lightHomeCanvas = Color(0xFFF2F0EC);
  static const Color lightCard = Color(0xFFF3F1EC);
  static const Color lightWell = Color(0xFFE2DFD8);
  static const Color lightActivePill = Color(0xFFF8F6F2);
  static const Color lightHairline = Color(0xFFCEC9BF);
  static const Color lightInk = Color(0xFF262421);
  static const Color lightMuted = Color(0xFF5F5B54);
  static const Color lightStudioGreen = Color(0xFF4F8A68);
  static const Color lightStudioBlue = Color(0xFF286996);

  static Color canvas(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (context.tokens.isAppleX) {
      return isDark ? Colors.black : Colors.white;
    }
    if (context.tokens.isMinxM3e) {
      return isDark ? MinxPalette.canvas(context) : lightCanvas;
    }
    return isDark ? const Color(0xFF000000) : lightCanvas;
  }

  static Color cardSurface(BuildContext context) {
    final studio = ClassicLabStyle.of(context);
    if (studio != null) return context.tokens.surfaceHigh;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (context.tokens.isAppleX) {
      return isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF5F5F7);
    }
    if (context.tokens.isMinxM3e) {
      return isDark ? MinxPalette.groupedSurface(context) : lightCard;
    }
    return isDark ? const Color(0xFF0A0B0E) : lightCard;
  }

  static Color capsuleFill(BuildContext context) {
    final studio = ClassicLabStyle.of(context);
    if (studio != null) return context.tokens.surface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (context.tokens.isAppleX) {
      return isDark ? const Color(0xFF28282B) : const Color(0xFFEBEBF0);
    }
    if (context.tokens.isMinxM3e) {
      return isDark ? MinxPalette.groupedSurface(context) : lightWell;
    }
    return isDark ? const Color(0xFF151618) : lightWell;
  }

  static Color capsuleActiveFill(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (context.tokens.isAppleX) {
      return isDark ? const Color(0xFF424245) : Colors.white;
    }
    if (context.tokens.isMinxM3e) {
      return isDark ? MinxPalette.elevatedFill(context) : lightActivePill;
    }
    return isDark ? const Color(0xFF3A3B3F) : lightActivePill;
  }

  static Color hairline(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (context.tokens.isAppleX) {
      return isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    }
    if (context.tokens.isMinxM3e) {
      return isDark ? MinxPalette.glassBorder(context) : lightHairline;
    }
    return isDark ? Colors.white.withAlpha(22) : lightHairline;
  }

  static Color subtleText(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (context.tokens.isAppleX) {
      return isDark ? const Color(0xFF9A9AA2) : const Color(0xFF63636A);
    }
    if (context.tokens.isMinxM3e) {
      return isDark ? MinxPalette.secondaryLabel(context) : lightMuted;
    }
    return isDark ? const Color(0xFF8E9096) : lightMuted;
  }

  static Color primaryText(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (context.tokens.isAppleX) {
      return isDark ? Colors.white : const Color(0xFF0E1217);
    }
    if (context.tokens.isMinxM3e) {
      return isDark ? MinxPalette.label(context) : lightInk;
    }
    return isDark ? const Color(0xFFF5F6F8) : lightInk;
  }

  static Color switchAccent(BuildContext context) {
    final studio = ClassicLabStyle.of(context);
    if (studio != null) return studio.accent;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (context.tokens.isMinxM3e) {
      return isDark ? MinxPalette.signalGreen(context) : lightStudioGreen;
    }
    return isDark ? activeGreen : lightStudioGreen;
  }
}

/// Circular translucent glass back button matching the minimalist top-left
/// navigation affordance inside each dedicated Sound Lab tool section.
class SoundLabBackButton extends StatelessWidget {
  const SoundLabBackButton({
    required this.onTap,
    super.key,
  });

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final fg = SoundLabMinimalPalette.primaryText(context);
      return Semantics(
        button: true,
        label: 'Back to Sound Lab',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AppleXGlassCapsule(
            borderRadius: BorderRadius.circular(999),
            dark: isDark,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 24,
                  color: fg,
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (context.tokens.isMinxM3e) {
      return MinxGlassIconButton(
        icon: Icons.chevron_left_rounded,
        tooltip: 'Back to Sound Lab',
        size: 40,
        iconSize: 24,
        onTap: onTap,
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    return Semantics(
      button: true,
      label: 'Back to Sound Lab',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark
                ? Colors.white.withAlpha(12)
                : SoundLabMinimalPalette.cardSurface(context),
            border: Border.all(
              color: isDark
                  ? Colors.white.withAlpha(30)
                  : SoundLabMinimalPalette.hairline(context),
              width: 0.8,
            ),
          ),
          child: Center(
            child: Icon(
              Icons.chevron_left_rounded,
              size: 24,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean master toggle row (`icon + title + luxury switch`) with optional
/// subtitle, modeled after minimalist flagship audio screens.
class SoundLabToggleRow extends StatelessWidget {
  const SoundLabToggleRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.accent,
    super.key,
  });

  final Widget icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final isMR = context.tokens.isMinxM3e;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isMR ? 6 : 0,
        vertical: 10,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(width: 24, height: 24, child: Center(child: icon)),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: context.text.titleMedium?.copyWith(
                    color: fg,
                    fontSize: ClassicLabStyle.of(context) != null ? 16 : 15.2,
                    fontWeight: ClassicLabStyle.of(context) != null ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -0.2,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: context.text.bodySmall?.copyWith(
                      color: muted,
                      fontSize: 11.8,
                      height: 1.32,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          SkiftLuxurySwitch(
            value: value,
            semanticsLabel: title,
            activeColor: ClassicLabStyle.of(context)?.accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
    if (isMR) {
      return Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          splashColor: fg.withAlpha(18),
          highlightColor: fg.withAlpha(10),
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(!value);
          },
          child: content,
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: content,
    );
  }
}

/// Clean borderless navigation/action row (`icon + title + trailing value + >`).
class SoundLabActionRow extends StatelessWidget {
  const SoundLabActionRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailingValue,
    this.trailingHighlight = false,
    this.subtitle,
    this.showChevron = true,
    this.activeAccent,
    super.key,
  });

  final Widget icon;
  final String title;
  final String? subtitle;
  final String? trailingValue;
  final bool trailingHighlight;
  final bool showChevron;
  final Color? activeAccent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isMR = context.tokens.isMinxM3e;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final highlightColor =
        activeAccent ?? SoundLabMinimalPalette.switchAccent(context);

    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isMR ? 6 : 0,
        vertical: 11.5,
      ),
      child: Row(
        children: [
          SizedBox(width: 24, height: 24, child: Center(child: icon)),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleMedium?.copyWith(
                    color: fg,
                    fontSize: 14.7,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.15,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 1.5),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: muted,
                      fontSize: 11.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailingValue != null && trailingValue!.isNotEmpty) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 112),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (trailingHighlight) ...[
                    Icon(
                      Icons.bolt_rounded,
                      size: 13.5,
                      color: highlightColor,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      trailingValue!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium?.copyWith(
                        color: trailingHighlight ? fg : muted,
                        fontSize: 12.8,
                        fontWeight: trailingHighlight
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (showChevron) ...[
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: muted.withAlpha(180),
            ),
          ],
        ],
      ),
    );

    if (isMR) {
      return Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          splashColor: fg.withAlpha(18),
          highlightColor: fg.withAlpha(10),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: content,
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: content,
    );
  }
}

/// Sleek capsule segmented control (`Dynamic | Manual` style) with smooth
/// spring pill glide transition animation across tabs.
class SoundLabCapsuleSegment<T> extends StatelessWidget {
  const SoundLabCapsuleSegment({
    required this.items,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    super.key,
  });

  final List<T> items;
  final T selected;
  final String Function(T item) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final isMR = context.tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final studio = ClassicLabStyle.of(context);
    final reduceMotion = studio?.still ?? MediaQuery.disableAnimationsOf(context);
    final fg = isDark
        ? const Color(0xFFF6F7FA)
        : SoundLabMinimalPalette.primaryText(context);
    final muted = isDark
        ? const Color(0xFFB5BAC7)
        : SoundLabMinimalPalette.subtleText(context);
    final trackBg = studio != null ? context.tokens.surfaceHigh : isMR
        ? (isDark
            ? MinxPalette.elevatedFill(context)
            : SoundLabMinimalPalette.lightWell)
        : (isDark
            ? const Color(0xFF191D26)
            : SoundLabMinimalPalette.lightWell);
    final trackBorder = isMR
        ? (isDark
            ? MinxPalette.glassBorder(context)
            : SoundLabMinimalPalette.lightHairline)
        : (isDark
            ? Colors.white.withAlpha(38)
            : SoundLabMinimalPalette.lightHairline);
    final pillDecoration = BoxDecoration(
      color: studio != null ? context.tokens.classicControl : isDark
          ? (isMR ? MinxPalette.monoPillBg(context) : const Color(0xFFF4F1EC))
          : SoundLabMinimalPalette.lightActivePill,
      borderRadius: BorderRadius.circular(19),
      border: !isDark
          ? Border.all(
              color: SoundLabMinimalPalette.lightHairline.withAlpha(155),
              width: 0.65,
            )
          : null,
      boxShadow: !isDark
          ? [
              BoxShadow(
                color: const Color(0xFF262421).withAlpha(18),
                blurRadius: 6,
                offset: const Offset(0, 1.5),
              ),
            ]
          : null,
    );
    final selectedIdx = items.indexOf(selected);
    final activeIdx = selectedIdx >= 0 ? selectedIdx : 0;

    Widget buildTabItem(T item, {required bool scrollable}) {
      final isSelected = item == selected;
      final labelColor = studio != null && isSelected ? context.tokens.onClassicControl : isSelected
          ? (isDark
              ? (isMR
                  ? MinxPalette.monoPillFg(context)
                  : const Color(0xFF101218))
              : SoundLabMinimalPalette.lightInk)
          : muted;
      final baseStyle = (context.text.bodyMedium ?? const TextStyle()).copyWith(
        color: labelColor,
        fontSize: 12.2,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
        letterSpacing: -0.05,
      );
      final pill = Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(19),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(19),
          splashColor: fg.withAlpha(20),
          highlightColor: fg.withAlpha(10),
          onTap: () {
            if (isSelected) return;
            HapticFeedback.selectionClick();
            onSelected(item);
          },
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: scrollable ? 14 : 6),
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: reduceMotion ? Duration.zero : MinxMotion.fast,
                curve: Curves.easeOutCubic,
                style: baseStyle,
                child: Text(
                  labelOf(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ),
      );
      return scrollable ? pill : Expanded(child: pill);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final estimatedTotalWidth = items.fold<double>(
          0.0,
          (sum, item) => sum + (labelOf(item).length * 7.6 + 30.0),
        );
        final needsScroll = items.length > 2 &&
            estimatedTotalWidth > (constraints.maxWidth - 8.0);

        return Container(
          height: 41,
          padding: const EdgeInsets.all(3.5),
          decoration: BoxDecoration(
            color: trackBg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: trackBorder,
              width: 0.8,
            ),
          ),
          child: needsScroll
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(19),
                  child: ScrollablePillGlideTrack(
                    selectedIndex: activeIdx,
                    pillDecoration: pillDecoration,
                    gap: 2.0,
                    reduceMotion: reduceMotion,
                    items: [
                      for (final item in items)
                        buildTabItem(item, scrollable: true),
                    ],
                  ),
                )
              : PillGlideTrack(
                  count: items.length,
                  selectedIndex: activeIdx,
                  pillDecoration: pillDecoration,
                  reduceMotion: reduceMotion,
                  child: Row(
                    children: [
                      for (final item in items)
                        buildTabItem(item, scrollable: false),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

/// Live acoustic frequency-response spline card displayed at the top of the
/// Equalizer section so users can read the exact 10-band mastering curve and
/// headroom telemetry at a glance before touching a single fader.
class SoundLabEqLiveCurveCard extends StatelessWidget {
  const SoundLabEqLiveCurveCard({
    required this.bands,
    required this.preampDb,
    required this.presetLabel,
    required this.bypassed,
    required this.accent,
    required this.onTap,
    super.key,
  });

  final List<double> bands;
  final double preampDb;
  final String presetLabel;
  final bool bypassed;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final maxBoost = bands.fold<double>(0.0, (m, g) => math.max(m, g));
    final minCut = bands.fold<double>(0.0, (m, g) => math.min(m, g));
    final isFlat = maxBoost < 0.05 && minCut > -0.05;
    final effectiveAccent = bypassed ? muted : accent;

    final peakLabel = isFlat
        ? 'FLAT 0.0 dB'
        : 'PK ${maxBoost >= 0.05 ? '+${maxBoost.toStringAsFixed(1)}' : minCut.toStringAsFixed(1)} dB';
    final preampLabel = preampDb.abs() < 0.05
        ? 'TRIM 0.0 dB'
        : 'TRIM ${preampDb > 0 ? '+' : ''}${preampDb.toStringAsFixed(1)} dB';

    final isAppleX = context.tokens.isAppleX;
    return Container(
      decoration: BoxDecoration(
        gradient: context.tokens.isMinxM3e || isAppleX
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [
                        const Color(0xFF111317),
                        const Color(0xFF08090C),
                      ]
                    : [
                        SoundLabMinimalPalette.lightCard,
                        SoundLabMinimalPalette.lightWell,
                      ],
              ),
        color: isAppleX
            ? (isDark ? const Color(0xFF121214) : const Color(0xFFF4F4F6))
            : (context.tokens.isMinxM3e
                ? SoundLabMinimalPalette.cardSurface(context)
                : null),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: !bypassed && !isFlat
              ? effectiveAccent.withAlpha(isAppleX ? 62 : 78)
              : hairline,
          width: 0.85,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          splashColor: fg.withAlpha(18),
          highlightColor: fg.withAlpha(10),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.equalizer_rounded,
                  size: 14,
                  color: effectiveAccent,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    presetLabel.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: fg,
                      size: 10.2,
                      weight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '$peakLabel · $preampLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: muted,
                        size: 9.5,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            SizedBox(
              height: 50,
              width: double.infinity,
              child: CustomPaint(
                painter: _EqResponseSplinePainter(
                  bands: bands,
                  accent: effectiveAccent,
                  isDark: isDark,
                  hairline: hairline,
                ),
              ),
            ),
          ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EqResponseSplinePainter extends CustomPainter {
  const _EqResponseSplinePainter({
    required this.bands,
    required this.accent,
    required this.isDark,
    required this.hairline,
  });

  final List<double> bands;
  final Color accent;
  final bool isDark;
  final Color hairline;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final midY = h * 0.5;

    // Subtle horizontal grid: +12, 0, -12 reference hairlines
    final gridPaint = Paint()
      ..color = hairline.withAlpha(isDark ? 95 : 130)
      ..strokeWidth = 0.65;
    canvas.drawLine(Offset(0, midY), Offset(w, midY), gridPaint);
    final faintGrid = Paint()
      ..color = hairline.withAlpha(isDark ? 45 : 70)
      ..strokeWidth = 0.5;
    canvas.drawLine(const Offset(0, 6), Offset(w, 6), faintGrid);
    canvas.drawLine(Offset(0, h - 6), Offset(w, h - 6), faintGrid);

    const count = 10;
    final pts = <Offset>[];
    for (var i = 0; i < count; i++) {
      final db = (i < bands.length ? bands[i] : 0.0).clamp(-12.0, 12.0);
      final x = (i / (count - 1)) * w;
      final norm = (db + 12.0) / 24.0;
      final y = (h - 8) * (1.0 - norm) + 4;
      pts.add(Offset(x, y));
    }

    final curve = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final cpX = (p0.dx + p1.dx) * 0.5;
      curve.cubicTo(cpX, p0.dy, cpX, p1.dy, p1.dx, p1.dy);
    }

    // Translucent area fill between curve and 0 dB center axis
    final fillPath = Path.from(curve)
      ..lineTo(pts.last.dx, midY)
      ..lineTo(pts.first.dx, midY)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accent.withAlpha(isDark ? 68 : 48),
          accent.withAlpha(10),
          accent.withAlpha(isDark ? 52 : 34),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawPath(fillPath, fillPaint);

    // Soft glow stroke behind main curve
    canvas.drawPath(
      curve,
      Paint()
        ..color = accent.withAlpha(64)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Crisp foreground spline
    canvas.drawPath(
      curve,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round,
    );

    // Active band nodes
    for (var i = 0; i < pts.length; i++) {
      final db = i < bands.length ? bands[i] : 0.0;
      if (db.abs() >= 0.15) {
        canvas.drawCircle(pts[i], 3.0, Paint()..color = accent);
        canvas.drawCircle(
          pts[i],
          1.3,
          Paint()..color = isDark ? Colors.white : Colors.black,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EqResponseSplinePainter oldDelegate) =>
      oldDelegate.bands != bands ||
      oldDelegate.accent != accent ||
      oldDelegate.isDark != isDark ||
      oldDelegate.hairline != hairline;
}

/// Tactile obsidian preset card displaying a live mini-spline preview of an
/// EQ curve alongside a bespoke icon and crisp title.
class SoundLabEqPresetCard extends StatelessWidget {
  SoundLabEqPresetCard({
    required EqPreset preset,
    required this.selected,
    required this.accent,
    required this.onTap,
    super.key,
  })  : label = preset.label,
        gains = preset.gains,
        icon = _iconForPreset(preset),
        onLongPress = null;

  const SoundLabEqPresetCard.custom({
    required this.gains,
    required this.selected,
    required this.accent,
    required this.onTap,
    super.key,
  })  : label = 'Custom',
        icon = Icons.tune_rounded,
        onLongPress = null;

  SoundLabEqPresetCard.saved({
    required CustomFxPreset preset,
    required this.selected,
    required this.accent,
    required this.onTap,
    this.onLongPress,
    super.key,
  })  : label = preset.name,
        gains = preset.eqPreviewGains10,
        icon = Icons.bookmark_rounded;

  final String label;
  final List<double> gains;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  static IconData _iconForPreset(EqPreset p) {
    final id = p.id.toLowerCase();
    if (id.contains('flat')) return Icons.linear_scale_rounded;
    if (id.contains('bass') || id.contains('sub')) return Icons.speaker_rounded;
    if (id.contains('vocal') || id.contains('voice')) return Icons.mic_rounded;
    if (id.contains('club') || id.contains('dance') || id.contains('edm')) {
      return Icons.surround_sound_rounded;
    }
    if (id.contains('rock') || id.contains('metal')) {
      return Icons.electric_bolt_rounded;
    }
    if (id.contains('warm') || id.contains('lofi') || id.contains('acoustic')) {
      return Icons.album_rounded;
    }
    if (id.contains('treble') || id.contains('air') || id.contains('bright')) {
      return Icons.auto_awesome_rounded;
    }
    if (id.contains('jazz') || id.contains('classic')) {
      return Icons.piano_rounded;
    }
    return Icons.tune_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final isMR = context.tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final selectedFg = isMR && selected ? MinxPalette.monoPillFg(context) : fg;
    final selectedMuted = isMR && selected
        ? MinxPalette.monoPillFg(context).withAlpha(185)
        : muted;
    final iconColor = isMR && selected
        ? MinxPalette.monoPillFg(context)
        : (selected ? accent : muted);

    return AnimatedContainer(
      duration: MinxMotion.fast,
      curve: MinxMotion.standard,
      decoration: BoxDecoration(
        gradient: selected && !isMR
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withAlpha(isDark ? 36 : 22),
                  isDark
                      ? const Color(0xFF101315)
                      : SoundLabMinimalPalette.lightActivePill,
                ],
              )
            : null,
        color: selected
            ? (isMR ? MinxPalette.monoPillBg(context) : null)
            : (isMR
                ? SoundLabMinimalPalette.cardSurface(context)
                : (isDark
                    ? const Color(0xFF0E1013)
                    : SoundLabMinimalPalette.lightCard)),
        borderRadius: BorderRadius.circular(isMR ? 999 : 12),
        border: Border.all(
          color: selected
              ? (isMR ? Colors.transparent : accent.withAlpha(isDark ? 165 : 190))
              : hairline,
          width: selected ? 1.0 : 0.75,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(isMR ? 999 : 12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(isMR ? 999 : 12),
          splashColor: selectedFg.withAlpha(20),
          highlightColor: selectedFg.withAlpha(10),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          onLongPress: onLongPress == null
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  onLongPress!();
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7.5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: iconColor,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(
                    color: selected ? selectedFg : muted,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(width: 7),
                SizedBox(
                  width: 24,
                  height: 14,
                  child: CustomPaint(
                    painter: _MiniPresetCurvePainter(
                      gains: gains,
                      color: isMR && selected
                          ? MinxPalette.monoPillFg(context)
                          : (selected ? accent : selectedMuted.withAlpha(165)),
                      selected: selected,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniPresetCurvePainter extends CustomPainter {
  const _MiniPresetCurvePainter({
    required this.gains,
    required this.color,
    required this.selected,
  });

  final List<double> gains;
  final Color color;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final midY = h * 0.5;

    // Quiet zero center line
    canvas.drawLine(
      Offset(0, midY),
      Offset(w, midY),
      Paint()
        ..color = color.withAlpha(42)
        ..strokeWidth = 0.6,
    );

    final count = gains.isEmpty ? 10 : gains.length;
    final pts = <Offset>[];
    for (var i = 0; i < count; i++) {
      final db = (i < gains.length ? gains[i] : 0.0).clamp(-10.0, 10.0);
      final x = count > 1 ? (i / (count - 1)) * w : w * 0.5;
      final norm = (db + 10.0) / 20.0;
      final y = (h - 4) * (1.0 - norm) + 2;
      pts.add(Offset(x, y));
    }

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final cpX = (p0.dx + p1.dx) * 0.5;
      path.cubicTo(cpX, p0.dy, cpX, p1.dy, p1.dx, p1.dy);
    }

    if (selected) {
      final fillPath = Path.from(path)
        ..lineTo(pts.last.dx, midY)
        ..lineTo(pts.first.dx, midY)
        ..close();
      canvas.drawPath(
        fillPath,
        Paint()..color = color.withAlpha(44),
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 1.7 : 1.25
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniPresetCurvePainter oldDelegate) =>
      oldDelegate.gains != gains ||
      oldDelegate.color != color ||
      oldDelegate.selected != selected;
}

/// Bespoke pro-audio brickwall limiter SVG icon: horizontal ceiling bar
/// smoothly capping an incoming peak waveform.
class SoundLabLimiterSvgIcon extends StatelessWidget {
  const SoundLabLimiterSvgIcon({
    required this.color,
    this.size = 20,
    super.key,
  });

  final Color color;
  final double size;

  static const String _svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3 6.5H21" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
  <path d="M3 17.5C5.2 17.5 6.4 13.8 7.8 10.6C8.5 9.1 9.5 8.5 11.2 8.5H12.8C14.5 8.5 15.5 9.1 16.2 10.6C17.6 13.8 18.8 17.5 21 17.5" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M9.5 12.6L12 10.2L14.5 12.6" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" opacity="0.72"/>
  <path d="M12 10.6V17.5" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" opacity="0.72"/>
</svg>
''';

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      _svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Compact obsidian glass toggle tile designed for side-by-side 2-column
/// mastering protection switches (e.g. Auto Preamp & Master Limiter).
class SoundLabMiniControlTile extends StatelessWidget {
  const SoundLabMiniControlTile({
    required this.icon,
    required this.title,
    required this.statusBadge,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final Widget icon;
  final String title;
  final String statusBadge;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final accent = SoundLabMinimalPalette.switchAccent(context);

    return AnimatedContainer(
      duration: MinxMotion.fast,
      curve: MinxMotion.standard,
      decoration: BoxDecoration(
        color: SoundLabMinimalPalette.capsuleFill(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: value
              ? accent.withAlpha(isDark ? 92 : 120)
              : hairline,
          width: 0.85,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          splashColor: fg.withAlpha(18),
          highlightColor: fg.withAlpha(10),
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(!value);
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 11, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    icon,
                    const Spacer(),
                    SkiftLuxurySwitch(
                      value: value,
                      semanticsLabel: title,
                      onChanged: onChanged,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(
                    color: fg,
                    fontSize: 13.3,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusBadge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SkiftTheme.mono(
                    color: value ? accent : muted,
                    size: 10,
                    weight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class EqFaderHeader extends StatelessWidget {
  const EqFaderHeader({
    super.key,
    required this.title,
    required this.muted,
    required this.scrollable,
  });

  final String title;
  final Color muted;
  final bool scrollable;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  title,
                  style: SkiftTheme.mono(
                    color: muted,
                    size: 10,
                    weight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                if (scrollable)
                  Text(
                    'Swipe for more bands',
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 9,
                      weight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Hold, then drag to adjust. Double-tap to reset.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: muted,
                ),
          ),
        ],
      );
}

/// Elevated Skift vertical precision Equalizer fader deck inside a floating
/// obsidian glass enclosure:
/// - Etched `+12 / 0 / -12` dB rail markers
/// - 10 frequency band faders (`31` .. `16K`) with dual boost/cut luminous fills
/// - Right-anchored Master Preamp trim strip with `AUTO` badge
/// - Inline deck actions (`Reset all bands` & `Save as preset`)
class SoundLabMinimalEqFaderBank extends StatelessWidget {
  const SoundLabMinimalEqFaderBank({
    required this.bands,
    required this.preampDb,
    required this.autoPreamp,
    required this.accent,
    required this.onBandChanged,
    required this.onPreampChanged,
    this.onResetBands,
    this.onSavePreset,
    super.key,
  });

  final List<double> bands;
  final double preampDb;
  final bool autoPreamp;
  final Color accent;
  final void Function(int bandIndex, double gainDb) onBandChanged;
  final ValueChanged<double> onPreampChanged;
  final VoidCallback? onResetBands;
  final VoidCallback? onSavePreset;

  static const List<String> shortFreqLabels = <String>[
    '31',
    '62',
    '125',
    '250',
    '500',
    '1K',
    '2K',
    '4K',
    '8K',
    '16K',
  ];

  String _formatVal(double v) {
    if (v.abs() < 0.05) return '0';
    final rounded = (v * 10).round() / 10.0;
    if ((rounded - rounded.roundToDouble()).abs() < 0.05) {
      return '${rounded > 0 ? '+' : ''}${rounded.round()}';
    }
    return '${rounded > 0 ? '+' : ''}${rounded.toStringAsFixed(1)}';
  }

  @override
  Widget build(BuildContext context) {
    const count = 10;
    const minSlotW = 42.0;
    const scaleWidth = 24.0;
    const gap = 4.0;
    const dividerWidth = 1.0;
    const dividerPad = 5.0;
    const trimWidth = 50.0;
    const fullWidth = scaleWidth + gap + count * minSlotW +
        dividerPad * 2 + dividerWidth + trimWidth;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final cutAccent = isDark ? const Color(0xFF7FA6C9) : const Color(0xFF4C7294);

    return Container(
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
              title: '10-BAND CONSOLE',
              muted: muted,
              scrollable: constraints.maxWidth < fullWidth,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 264,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Etched dB scale rail
                SizedBox(
                  width: scaleWidth,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 52),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '+12',
                          style: SkiftTheme.mono(
                            color: muted.withAlpha(140),
                            size: 8.5,
                            weight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '0',
                          style: SkiftTheme.mono(
                            color: muted.withAlpha(190),
                            size: 8.5,
                            weight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '-12',
                          style: SkiftTheme.mono(
                            color: muted.withAlpha(140),
                            size: 8.5,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: gap),
                // Horizontally scrollable 10-band precision fader bank
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final slotW = math.max(
                        minSlotW,
                        constraints.maxWidth / count,
                      );
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: SizedBox(
                          width: slotW * count,
                          child: Row(
                            children: List.generate(count, (i) {
                              final db = i < bands.length ? bands[i] : 0.0;
                              final label = i < shortFreqLabels.length
                                  ? shortFreqLabels[i]
                                  : EqPreset.bandLabels[i];
                              final bandColor = Color.lerp(
                                const Color(0xffabccff),
                                i < count / 2 ? const Color(0xffffa57d) : const Color(0xff82e4ce),
                                (2 * i / math.max(1, count - 1) - 1).abs(),
                              )!;
                              return SizedBox(
                                width: slotW,
                                child: _MinimalVerticalFaderColumn(
                                  key: Key('eq_minimal_band_$i'),
                                  plusKey: Key('eq_band_${i}_plus'),
                                  minusKey: Key('eq_band_${i}_minus'),
                                  topLabel: _formatVal(db),
                                  bottomLabel: label,
                                  value: db,
                                  min: -12.0,
                                  max: 12.0,
                                  accent: ClassicLabStyle.of(context) != null
                                      ? (isDark ? bandColor : Color.lerp(bandColor, Colors.black, .43)!)
                                      : db < -0.05 ? cutAccent : accent,
                                  locked: false,
                                  onChanged: (next) => onBandChanged(i, next),
                                ),
                              );
                            }),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 20,
                    horizontal: dividerPad,
                  ),
                  child: VerticalDivider(
                    width: dividerWidth,
                    thickness: 0.8,
                    color: hairline,
                  ),
                ),
                // Right-anchored Master Trim / Preamp strip for thumb ergonomics
                SizedBox(
                  width: trimWidth,
                  child: _MinimalVerticalFaderColumn(
                    key: const Key('eq_minimal_preamp_fader'),
                    plusKey: const Key('eq_preamp_plus'),
                    minusKey: const Key('eq_preamp_minus'),
                    topLabel: _formatVal(preampDb),
                    bottomLabel: autoPreamp ? 'Auto' : 'Trim',
                    value: preampDb,
                    min: -24.0,
                    max: 24.0,
                    accent: autoPreamp ? muted : SkiftPalette.sunnyYellow,
                    locked: autoPreamp,
                    onChanged: onPreampChanged,
                  ),
                ),
              ],
            ),
          ),
          if (onResetBands != null || onSavePreset != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: hairline),
            const SizedBox(height: 10),
            Row(
              children: [
                if (onResetBands != null)
                  Expanded(
                    child: GestureDetector(
                      key: const Key('fx_flat_eq_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onResetBands!();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withAlpha(8)
                              : SoundLabMinimalPalette.lightWell,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.refresh_rounded, size: 15, color: muted),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Reset bands',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: fg,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (onResetBands != null && onSavePreset != null)
                  const SizedBox(width: 8),
                if (onSavePreset != null)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onSavePreset!();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 6,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withAlpha(isDark ? 26 : 22),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: accent.withAlpha(90),
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.bookmark_add_outlined,
                              size: 15,
                              color: accent,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Save preset',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: fg,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact tactile `+` / `-` fine-step button for every EQ meter column.
/// Single tap steps by exact `0.1 dB`; press-and-hold auto-repeats smoothly
/// (`0.1 dB` then `0.5 dB`) so users can dial in exact levels effortlessly.
class EqMeterStepButton extends StatefulWidget {
  const EqMeterStepButton({
    required this.isIncrement,
    required this.enabled,
    required this.accent,
    required this.onStep,
    this.width = 24,
    this.height = 19,
    super.key,
  });

  final bool isIncrement;
  final bool enabled;
  final Color accent;
  final ValueChanged<double> onStep;
  final double width;
  final double height;

  @override
  State<EqMeterStepButton> createState() => _EqMeterStepButtonState();
}

class _EqMeterStepButtonState extends State<EqMeterStepButton> {
  Timer? _repeatTimer;
  int _repeatTicks = 0;
  bool _pressed = false;

  void _fireStep(double magnitude) {
    if (!widget.enabled) return;
    HapticFeedback.selectionClick();
    widget.onStep(widget.isIncrement ? magnitude : -magnitude);
  }

  void _startHoldRepeat() {
    if (!widget.enabled) return;
    _stopHoldRepeat();
    _repeatTicks = 0;
    setState(() => _pressed = true);
    _fireStep(0.1);
    _repeatTimer = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (!mounted || !widget.enabled) {
        _stopHoldRepeat();
        return;
      }
      _repeatTicks++;
      _fireStep(_repeatTicks >= 5 ? 0.5 : 0.1);
    });
  }

  void _stopHoldRepeat() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
    if (_pressed && mounted) {
      setState(() => _pressed = false);
    } else {
      _pressed = false;
    }
  }

  @override
  void dispose() {
    _repeatTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final canTap = widget.enabled;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: canTap ? () => _fireStep(0.1) : null,
      onLongPressStart: canTap ? (_) => _startHoldRepeat() : null,
      onLongPressEnd: (_) => _stopHoldRepeat(),
      onLongPressCancel: _stopHoldRepeat,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: _pressed
              ? widget.accent.withAlpha(isDark ? 55 : 42)
              : (isDark
                  ? Colors.white.withAlpha(canTap ? 13 : 5)
                  : SoundLabMinimalPalette.lightWell),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: _pressed
                ? widget.accent.withAlpha(170)
                : hairline.withAlpha(canTap ? 185 : 85),
            width: 0.75,
          ),
        ),
        child: Center(
          child: Icon(
            widget.isIncrement ? Icons.add_rounded : Icons.remove_rounded,
            size: 12.5,
            color: canTap
                ? (_pressed ? widget.accent : fg.withAlpha(215))
                : muted.withAlpha(90),
          ),
        ),
      ),
    );
  }
}

class _MinimalVerticalFaderColumn extends StatefulWidget {
  const _MinimalVerticalFaderColumn({
    required this.topLabel,
    required this.bottomLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.accent,
    required this.locked,
    required this.onChanged,
    this.plusKey,
    this.minusKey,
    super.key,
  });

  final String topLabel;
  final String bottomLabel;
  final double value;
  final double min;
  final double max;
  final Color accent;
  final bool locked;
  final ValueChanged<double> onChanged;
  final Key? plusKey;
  final Key? minusKey;

  @override
  State<_MinimalVerticalFaderColumn> createState() =>
      _MinimalVerticalFaderColumnState();
}

class _MinimalVerticalFaderColumnState
    extends State<_MinimalVerticalFaderColumn> {
  static const Duration _holdFocusDelay = Duration(milliseconds: 140);

  bool _dragging = false;
  late double _liveValue;
  double _dragStartGlobalY = 0.0;
  double _dragStartValue = 0.0;
  StudioScrollLockController? _heldScrollLock;

  @override
  void initState() {
    super.initState();
    _liveValue = widget.value;
  }

  @override
  void didUpdateWidget(covariant _MinimalVerticalFaderColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && (widget.value - oldWidget.value).abs() >= 0.001) {
      _liveValue = widget.value;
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

  void _updateHold(double globalY, double trackHeight) {
    if (!_dragging || widget.locked || trackHeight <= 0) return;
    final deltaY = _dragStartGlobalY - globalY;
    final raw =
        _dragStartValue + (deltaY / trackHeight) * (widget.max - widget.min);
    final snapped = (raw * 10).round() / 10.0; // clean 0.1 dB steps
    final clamped = snapped.clamp(widget.min, widget.max);
    final current = _liveValue;
    if ((clamped - current).abs() >= 0.05) {
      setState(() => _liveValue = clamped);
      if (clamped.abs() < 0.05 && current.abs() >= 0.05) {
        HapticFeedback.lightImpact();
      }
      widget.onChanged(clamped);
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
    final next = (((current + delta) * 10.0).round() / 10.0)
        .clamp(widget.min, widget.max);
    if ((next - current).abs() >= 0.01) {
      _liveValue = next;
      if (next.abs() < 0.05 && current.abs() >= 0.05) {
        HapticFeedback.lightImpact();
      }
      widget.onChanged(next);
    }
  }

  String _dialogTitle() {
    final lbl = widget.bottomLabel.trim();
    if (lbl.isNotEmpty && lbl.codeUnitAt(0) >= 48 && lbl.codeUnitAt(0) <= 57) {
      return '$lbl Hz';
    }
    return lbl;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final isActive = _liveValue.abs() >= 0.05;
    final norm = ((_liveValue - widget.min) / (widget.max - widget.min))
        .clamp(0.0, 1.0);

    final edit = widget.locked
              ? null
              : () => showStudioParamInputDialog(
                    context: context,
                    label: _dialogTitle(),
                    valueText: '${widget.topLabel} dB',
                    value: widget.value,
                    min: widget.min,
                    max: widget.max,
                    defaultValue: 0.0,
                    accent: widget.accent,
                    onChanged: (v) {
                      _liveValue = v;
                      widget.onChanged(v);
                    },
                  );
    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: edit,
          child: Text(
            _dragging?_liveValue.toStringAsFixed(1):widget.topLabel,
            maxLines: 1,
            style: SkiftTheme.mono(
              color: _dragging
                  ? widget.accent
                  : (isActive ? fg : muted),
              size: 11.2,
              weight: isActive || _dragging ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 5),
        EqMeterStepButton(
          key: widget.plusKey,
          isIncrement: true,
          enabled: !widget.locked && widget.value < widget.max - 0.01,
          accent: widget.accent,
          onStep: _stepBy,
        ),
        const SizedBox(height: 6),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final trackH = constraints.maxHeight;
              return RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: widget.locked
                    ? const <Type, GestureRecognizerFactory>{}
                    : <Type, GestureRecognizerFactory>{
                        // Hold-to-focus (140 ms) protects against accidental
                        // tweaks during taps or page scrolling.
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
                            lp.onLongPressMoveUpdate = (d) =>
                                _updateHold(d.globalPosition.dy, trackH);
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
                              HapticFeedback.mediumImpact();
                              setState(() => _liveValue = 0.0);
                              widget.onChanged(0.0);
                            };
                          },
                        ),
                      },
                child: Center(
                  child: SizedBox(
                    width: 28,
                    height: trackH,
                    child: CustomPaint(
                      painter: _MinimalSplitSlotPainter(
                        classic: ClassicLabStyle.of(context) != null,
                        norm: norm,
                        isDark: isDark,
                        isActive: isActive,
                        isDragging: _dragging,
                        accent: widget.accent,
                        locked: widget.locked,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        EqMeterStepButton(
          key: widget.minusKey,
          isIncrement: false,
          enabled: !widget.locked && widget.value > widget.min + 0.01,
          accent: widget.accent,
          onStep: _stepBy,
        ),
        const SizedBox(height: 5),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: ClassicLabStyle.of(context) == null ? null : edit,
          child: Text(
          widget.bottomLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodySmall?.copyWith(
            color: _dragging ? fg : muted,
            fontSize: 11.2,
            fontWeight: _dragging ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        ),
      ],
    );
  }
}

class _MinimalSplitSlotPainter extends CustomPainter {
  const _MinimalSplitSlotPainter({
    required this.classic,
    required this.norm,
    required this.isDark,
    required this.isActive,
    required this.isDragging,
    required this.accent,
    required this.locked,
  });

  final bool classic;
  final double norm;
  final bool isDark;
  final bool isActive;
  final bool isDragging;
  final Color accent;
  final bool locked;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final h = size.height;
    final midY = h * 0.5;
    if (classic) {
      final y = (h - 12) * (1 - norm) + 6;
      final ink = locked ? accent.withAlpha(95) : accent;
      final pen = Paint()..strokeWidth = 7..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx, 5), Offset(cx, h - 5), pen..color = ink.withAlpha(48));
      canvas.drawLine(Offset(cx, midY), Offset(cx, y), pen..color = ink);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, y), width: isDragging ? 24 : 19, height: 13),
          const Radius.circular(6),
        ),
        pen,
      );
      canvas.drawLine(Offset(cx - 4, y), Offset(cx + 4, y), pen..strokeWidth = 1.6..color = isDark ? Colors.black87 : Colors.white);
      return;
    }
    const trackW = 5.0;
    const centerGap = 10.0;
    const halfW = trackW * 0.5;

    final trackColor = isDark
        ? const Color(0xFF2B2D2A)
        : SoundLabMinimalPalette.lightHairline;
    final trackPaint = Paint()..color = trackColor;

    // Upper split track (0 .. +12 dB)
    final topRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - halfW, 4, cx + halfW, midY - centerGap),
      const Radius.circular(3),
    );
    canvas.drawRRect(topRect, trackPaint);

    // Lower split track (0 .. -12 dB)
    final bottomRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - halfW, midY + centerGap, cx + halfW, h - 4),
      const Radius.circular(3),
    );
    canvas.drawRRect(bottomRect, trackPaint);

    // Center zero tick dot for instant visual calibration
    canvas.drawCircle(
      Offset(cx, midY),
      isActive ? 2.0 : 1.6,
      Paint()
        ..color = isActive
            ? accent.withAlpha(200)
            : (isDark ? Colors.white.withAlpha(46) : Colors.black.withAlpha(46)),
    );

    final thumbY = (h - 8) * (1.0 - norm) + 4;

    // Active luminous fill from center zero toward thumb
    if (isActive || isDragging) {
      final fillTop = math.min(midY, thumbY);
      final fillBot = math.max(midY, thumbY);
      final fillPaint = Paint()
        ..color = (locked ? Colors.white.withAlpha(120) : accent)
            .withAlpha(isDragging ? 245 : 190);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(cx - halfW, fillTop, cx + halfW, fillBot),
          const Radius.circular(3),
        ),
        fillPaint,
      );
    }

    // Precision machined pill cap (always gently visible so faders invite touch)
    final thumbW = isDragging ? 11.0 : (isActive ? 9.0 : 7.5);
    final thumbH = isDragging ? 15.0 : (isActive ? 12.5 : 8.5);
    if (isDragging) {
      canvas.drawCircle(
        Offset(cx, thumbY),
        13,
        Paint()..color = accent.withAlpha(48),
      );
    }
    final thumbRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, thumbY),
        width: thumbW,
        height: thumbH,
      ),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      thumbRect,
      Paint()
        ..color = (isActive || isDragging)
            ? (isDark ? const Color(0xFFF2F4F0) : const Color(0xFF34322E))
            : (isDark ? const Color(0xFF454846) : const Color(0xFF9E998F)),
    );
    if (isActive || isDragging) {
      canvas.drawLine(
        Offset(cx - thumbW * 0.28, thumbY),
        Offset(cx + thumbW * 0.28, thumbY),
        Paint()
          ..color = isDark
              ? const Color(0xFF181A1D)
              : SoundLabMinimalPalette.lightActivePill
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MinimalSplitSlotPainter oldDelegate) =>
      oldDelegate.classic != classic ||
      oldDelegate.norm != norm ||
      oldDelegate.isDark != isDark ||
      oldDelegate.isActive != isActive ||
      oldDelegate.isDragging != isDragging ||
      oldDelegate.accent != accent ||
      oldDelegate.locked != locked;
}
