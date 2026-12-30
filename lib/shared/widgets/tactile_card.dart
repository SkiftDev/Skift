import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';

/// Clean TYFS-styled rounded container surface with crisp hairline border
/// and native ink ripple support.
class TactileCard extends StatelessWidget {
  const TactileCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.color,
    this.borderColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderRadius = BorderRadius.circular(radius);
    final content = Padding(padding: padding, child: child);
    final defaultBg = isDark ? tokens.surface : const Color(0xFFF3F1EC);
    final defaultBorder = isDark
        ? tokens.border.withAlpha(170)
        : const Color(0xFFCEC9BF);

    return Material(
      color: color ?? defaultBg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(
          color: borderColor ?? defaultBorder,
          width: 1,
        ),
      ),
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: borderRadius,
              child: content,
            )
          : content,
    );
  }
}
