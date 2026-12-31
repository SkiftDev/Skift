import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import 'classic_settings_icons.dart';
import 'classic_heading.dart';
import 'library_interactions.dart';
import 'minx_m3e_player_kit.dart';

final ui.ImageFilter _kFloatingMoreGlassBlur =
    ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28);

// An opacity layer around the panel would hide the backdrop during entry.
RouteTransitionsBuilder _glassTransition(
  BuildContext context,
  Alignment alignment,
) {
  if (LibraryInteractions.reduceMotionOf(context)) {
    return (_, __, ___, child) => child;
  }
  return (_, animation, __, child) => MinxM3ePlayerMotion.glassPanel(
        child,
        animation,
        alignment: alignment,
      );
}

/// Presents a floating Liquid Glass More modal matching the music player's
/// `_TrackMorePanel` popover aesthetic (translucent blur, 16px radius,
/// smooth scale transition, tap-outside dismissal, no bottom sheet bar).
Future<T?> showSkiftFloatingMoreModal<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  AlignmentGeometry alignment = Alignment.center,
  EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
    horizontal: 18,
    vertical: 20,
  ),
  String barrierLabel = 'More options',
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final scaleAlignment = alignment is Alignment ? alignment : Alignment.center;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withAlpha(isDark ? 92 : 48),
    transitionDuration: MinxM3ePlayerMotion.glassDuration,
    pageBuilder: (dialogCtx, _, __) {
      return Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: Padding(
            padding: padding,
            child: Align(
              alignment: alignment,
              child: builder(dialogCtx),
            ),
          ),
        ),
      );
    },
    transitionBuilder: _glassTransition(context, scaleAlignment),
  );
}

/// Floating Liquid Glass container mirroring the music player's MORE modal.
class SkiftFloatingMoreModal extends StatelessWidget {
  const SkiftFloatingMoreModal({
    required this.children,
    this.header,
    this.maxWidth = 296,
    super.key,
  });

  final Widget? header;
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final modalWidth = math.min(maxWidth, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      220.0,
      screenSize.height - safePad.top - safePad.bottom - 88.0,
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));
    final dividerColor =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(14);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          width: modalWidth,
          decoration: BoxDecoration(
            borderRadius: modalRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 26),
                blurRadius: 34,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: modalRadius,
            child: BackdropFilter(
              filter: _kFloatingMoreGlassBlur,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: modalRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF222832).withAlpha(132),
                            const Color(0xFF151922).withAlpha(150),
                          ]
                        : [
                            Colors.white.withAlpha(176),
                            const Color(0xFFF5F6FA).withAlpha(192),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(42)
                        : Colors.black.withAlpha(18),
                    width: 0.75,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (header != null) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 13, 14, 11),
                        child: header!,
                      ),
                      Divider(
                        height: 0.75,
                        thickness: 0.75,
                        color: dividerColor,
                      ),
                    ],
                    Flexible(
                      child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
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
    );
  }
}

/// Hairline separator inside a [SkiftFloatingMoreModal].
class SkiftFloatingMoreDivider extends StatelessWidget {
  const SkiftFloatingMoreDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: Divider(
        height: 0.75,
        thickness: 0.75,
        color: isDark ? Colors.white.withAlpha(22) : Colors.black.withAlpha(14),
      ),
    );
  }
}

/// Compact tactile row inside [SkiftFloatingMoreModal], matching
/// `_MoreFloatingMenuItem` from the music player's MORE popover.
class SkiftFloatingMoreItem extends StatefulWidget {
  const SkiftFloatingMoreItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.classicSvg,
    this.subtitle,
    this.iconColor,
    this.labelColor,
    this.leadingWidget,
    this.trailing,
    this.enabled = true,
    this.destructive = false,
    super.key,
  });

  final IconData icon;
  final String? classicSvg;
  final String label;
  final String? subtitle;
  final Color? iconColor;
  final Color? labelColor;
  final Widget? leadingWidget;
  final Widget? trailing;
  final bool enabled;
  final bool destructive;
  final VoidCallback onTap;

  @override
  State<SkiftFloatingMoreItem> createState() => _SkiftFloatingMoreItemState();
}

/// Presents a centered floating Liquid Glass feature modal matching the
/// Audio Output (`ConnectDeviceSheet`) dialog aesthetic: subtle scrim,
/// smooth scale entrance, keyboard-aware inset, 16px frosted glass,
/// optically centered header (no close X), and edge-to-edge bottom `Done` bar.
Future<T?> showSkiftGlassFeatureModal<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String barrierLabel = 'Dismiss modal',
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withAlpha(22),
    transitionDuration: MinxM3ePlayerMotion.glassDuration,
    pageBuilder: (dialogContext, _, __) {
      final bottomInset = MediaQuery.viewInsetsOf(dialogContext).bottom;
      return AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SafeArea(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              child: Material(
                type: MaterialType.transparency,
                child: builder(dialogContext),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: _glassTransition(context, Alignment.center),
  );
}

/// Centered Liquid Glass modal shell matching `ConnectDeviceSheet` (Audio Output).
class SkiftGlassFeatureModal extends StatelessWidget {
  const SkiftGlassFeatureModal({
    required this.title,
    required this.children,
    this.listSliver,
    this.doneEnabled = true,
    this.subtitle,
    this.headerTrailing,
    this.doneLabel = 'Done',
    this.doneButtonKey,
    this.onDone,
    this.maxWidth = 400,
    this.maxHeight = 650,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? headerTrailing;
  final List<Widget> children;
  final String doneLabel;
  final bool doneEnabled;

  /// Optional lazy list beneath the header and controls, sharing one viewport.
  final Widget? listSliver;
  final Key? doneButtonKey;
  final VoidCallback? onDone;
  final double maxWidth;
  final double maxHeight;

  /// Translucent inner card fill matching Audio Output's `softCardFill`.
  static Color cardFill(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9);
  }

  /// Crisp hairline matching Audio Output's dividers & subtle card borders.
  static Color hairline(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
  }

  /// Primary text ink inside the Liquid Glass modal.
  static Color primaryInk(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? Colors.white : const Color(0xFF0E1015);
  }

  /// Muted text ink inside the Liquid Glass modal.
  static Color mutedInk(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = primaryInk(context);
    final muted = mutedInk(context);
    final line = hairline(context);
    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final usableH = math.max(
      240.0,
      screenSize.height - safePad.top - safePad.bottom - viewInsets.bottom,
    );
    final modalWidth = math.min(maxWidth, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      220.0,
      math.min(math.min(usableH * 0.84, maxHeight), usableH - 40.0),
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));

    Widget scrollArea({required Widget child}) {
      const padding = EdgeInsets.fromLTRB(18, 20, 18, 16);
      if (listSliver == null) {
        return SingleChildScrollView(padding: padding, child: child);
      }
      return CustomScrollView(
        shrinkWrap: true,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(padding: padding.copyWith(bottom: 0), child: child),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            sliver: listSliver!,
          ),
        ],
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          width: modalWidth,
          decoration: BoxDecoration(
            borderRadius: modalRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 26),
                blurRadius: 34,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: modalRadius,
            child: BackdropFilter(
              filter: _kFloatingMoreGlassBlur,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: modalRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF222832).withAlpha(132),
                            const Color(0xFF151922).withAlpha(150),
                          ]
                        : [
                            Colors.white.withAlpha(176),
                            const Color(0xFFF5F6FA).withAlpha(192),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(42)
                        : Colors.black.withAlpha(18),
                    width: 0.75,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: scrollArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal:
                                          headerTrailing != null ? 36 : 0,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        context.tokens.isClassic ? ClassicHeading(title, size: 21)
                                            : Text(
                                          title,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              context.text.titleLarge?.copyWith(
                                            color: fg,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 18.5,
                                            letterSpacing: -0.25,
                                          ),
                                        ),
                                        if (subtitle != null &&
                                            subtitle!.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            subtitle!,
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.text.bodySmall
                                                ?.copyWith(
                                              color: muted,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w400,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (headerTrailing != null)
                                    Positioned(
                                      right: 0,
                                      child: headerTrailing!,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            ...children,
                          ],
                        ),
                      ),
                    ),
                    Divider(
                      height: 0.65,
                      thickness: 0.65,
                      color: line,
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: doneButtonKey ??
                            const Key('glass_feature_modal_done_btn'),
                        splashColor: fg.withAlpha(20),
                        highlightColor: fg.withAlpha(12),
                        onTap: !doneEnabled
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                if (onDone != null) {
                                  onDone!();
                                } else {
                                  Navigator.of(context).pop();
                                }
                              },
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: Center(
                            child: Text(
                              doneLabel,
                              style: context.text.titleMedium?.copyWith(
                                color: doneEnabled ? fg : muted,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
                              ),
                            ),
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
    );
  }
}

class _SkiftFloatingMoreItemState extends State<SkiftFloatingMoreItem> {
  final ValueNotifier<bool> _pressed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final useClassicSvg = !context.tokens.isMinxM3e;
    final baseInk = isDark ? Colors.white : const Color(0xFF0E1015);
    const destructiveColor = Color(0xFFFF6B81);
    final effectiveLabelColor = !widget.enabled
        ? baseInk.withAlpha(90)
        : (widget.labelColor ??
            (widget.destructive ? destructiveColor : baseInk));
    final effectiveIconColor = !widget.enabled
        ? baseInk.withAlpha(84)
        : (widget.iconColor ??
            (widget.destructive ? destructiveColor : baseInk));
    final mutedInk = isDark
        ? Colors.white.withAlpha(widget.enabled ? 148 : 76)
        : const Color(0xFF5A6070).withAlpha(widget.enabled ? 220 : 100);

    return RepaintBoundary(
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        label: widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.enabled ? (_) => _pressed.value = true : null,
          onTapUp: widget.enabled ? (_) => _pressed.value = false : null,
          onTapCancel: widget.enabled ? () => _pressed.value = false : null,
          onTap: widget.enabled
              ? () {
                  HapticFeedback.selectionClick();
                  widget.onTap();
                }
              : null,
          child: ValueListenableBuilder<bool>(
            valueListenable: _pressed,
            builder: (context, isPressed, _) {
              return AnimatedScale(
                duration: const Duration(milliseconds: 95),
                curve: Curves.easeOutCubic,
                scale: isPressed ? 0.96 : 1.0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 95),
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: isPressed
                        ? (isDark
                            ? Colors.white.withAlpha(32)
                            : Colors.black.withAlpha(16))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Center(
                          child: widget.leadingWidget ??
                              (useClassicSvg && widget.classicSvg != null
                                  ? ClassicSettingsIcons.build(
                                      widget.classicSvg!,
                                      context: context,
                                      size: 20,
                                      color: effectiveIconColor,
                                    )
                                  : Icon(
                                      widget.icon,
                                      size: 21.5,
                                      color: effectiveIconColor,
                                      shadows: isDark
                                          ? const [
                                              Shadow(
                                                color: Color(0x78000000),
                                                blurRadius: 6,
                                                offset: Offset(0, 1),
                                              ),
                                            ]
                                          : null,
                                    )),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodyLarge?.copyWith(
                                color: effectiveLabelColor,
                                fontSize: 14.8,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
                                height: 1.2,
                                shadows: isDark
                                    ? const [
                                        Shadow(
                                          color: Color(0x78000000),
                                          blurRadius: 6,
                                          offset: Offset(0, 1),
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                            if (widget.subtitle != null &&
                                widget.subtitle!.isNotEmpty) ...[
                              const SizedBox(height: 1.5),
                              Text(
                                widget.subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: mutedInk,
                                  fontSize: 11.2,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (widget.trailing != null) ...[
                        const SizedBox(width: 8),
                        widget.trailing!,
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
