import 'package:material_ui/material_ui.dart';

import '../../core/models/app_ui_style.dart';
import '../../core/theme/skift_theme.dart';

class IntroStylePicker extends StatelessWidget {
  const IntroStylePicker({
    super.key,
    required this.heading,
    required this.description,
    required this.inset,
    required this.compact,
    required this.landscape,
    required this.selection,
    required this.onSelected,
  });

  final Widget heading;
  final Widget description;
  final double inset;
  final bool compact;
  final bool landscape;
  final AppUiStyle? selection;
  final ValueChanged<AppUiStyle> onSelected;

  @override
  Widget build(BuildContext context) {
    final gap = compact ? 8.0 : 12.0;
    final title = Column(
      mainAxisSize: MainAxisSize.min,
      children: [heading, SizedBox(height: gap), description],
    );
    final choices = Padding(
      padding: EdgeInsets.only(left: landscape ? 0 : inset, right: inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: gap,
        children: [
          for (final style in AppUiStyle.values)
            _StyleOption(
              key: Key('intro_ui_style_${style.id}'),
              style: style,
              selected: selection == style,
              compact: compact,
              onTap: () => onSelected(style),
            ),
        ],
      ),
    );
    if (landscape) {
      return Row(
        children: [
          Expanded(flex: 2, child: SingleChildScrollView(child: title)),
          Expanded(flex: 3, child: SingleChildScrollView(child: choices)),
        ],
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [title, SizedBox(height: gap * 2), choices],
        ),
      ),
    );
  }
}

class _StyleOption extends StatelessWidget {
  const _StyleOption({
    super.key,
    required this.style,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final AppUiStyle style;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (caption, accent, icon) = switch (style) {
      AppUiStyle.classic => (
          'Original Skift UI',
          const Color(0xFFCEEF36),
          Icons.album_rounded,
        ),
      AppUiStyle.minxM3e => (
          'Google’s Material 3 Expressive',
          const Color(0xFFCAB4FF),
          Icons.interests_rounded,
        ),
      AppUiStyle.appleX => (
          'Inspired by Apple Music',
          const Color(0xFFFF98AD),
          Icons.music_note_rounded,
        ),
    };
    const muted = Color(0xFFC4BCB2);
    final radius = BorderRadius.circular(20);
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected
            ? Color.alphaBlend(
                accent.withValues(alpha: .10), const Color(0xFF171717))
            : const Color(0xFF242424),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? accent : const Color(0xFF403E3B),
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: 14, vertical: compact ? 9 : 16),
            child: Row(
              children: [
                Container(
                  width: compact ? 40 : 48,
                  height: compact ? 40 : 48,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius:
                        BorderRadius.circular(style.isAppleX ? 12 : 24),
                  ),
                  child: Icon(icon,
                      size: compact ? 26 : 30, color: const Color(0xFF171717)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            style.label,
                            style: SkiftTheme.display(
                              color: SkiftPalette.brandCream,
                              size: 18,
                              height: 1.2,
                              letterSpacing: -.3,
                            ),
                          ),
                          if (style == AppUiStyle.classic)
                            Text(
                              'Default',
                              style: SkiftTheme.display(
                                color: accent,
                                size: 12,
                                height: 1.3,
                                letterSpacing: .1,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        caption,
                        style: SkiftTheme.display(
                          color: muted,
                          size: 14,
                          weight: FontWeight.w500,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected ? accent : muted,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
