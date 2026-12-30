import 'package:material_ui/material_ui.dart';

import '../../../core/theme/skift_theme.dart';

/// A selectable icon or cover, with the selection attached to the artwork.
class ArtworkChoice extends StatelessWidget {
  const ArtworkChoice({
    required this.asset,
    required this.label,
    required this.selected,
    required this.onTap,
    this.size = 60,
    this.radius = 14,
    super.key,
  });

  final String asset;
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                border: Border.all(
                  color: selected ? colors.accent : Colors.transparent,
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(radius + 5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Image.asset(
                  asset,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomCenter,
                  excludeFromSemantics: true,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              style: context.text.labelLarge?.copyWith(
                fontSize: 13,
                letterSpacing: -.1,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? colors.accent : colors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
