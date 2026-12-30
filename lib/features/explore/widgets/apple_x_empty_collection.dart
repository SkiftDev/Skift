import 'package:material_ui/material_ui.dart';

import 'library_icon.dart';

/// Fills the space between the floating toolbar and dock. Short screens
/// and large text can scroll past the dock to reach every action.
class AppleXEmptyCollection extends StatelessWidget {
  const AppleXEmptyCollection({
    super.key,
    required this.glyph,
    required this.title,
    required this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
    this.busy = false,
  });

  final LibraryGlyph glyph;
  final String title;
  final String message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding:
            EdgeInsets.fromLTRB(24, insets.top + 76, 24, insets.bottom + 164),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CollectionSleeves(glyph),
                const SizedBox(height: 26),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.8,
                      height: 1.12,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.4,
                    color: Color(0xCFFFFFFF),
                  ),
                ),
                if (busy) ...[
                  const SizedBox(height: 24),
                  const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  ),
                ] else ...[
                  if (onAction != null && actionLabel != null) ...[
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: onAction,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(168, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 13,
                        ),
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF101015),
                        shape: const StadiumBorder(),
                        textStyle:
                            Theme.of(context).textTheme.labelLarge?.copyWith(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                      ),
                      icon: Icon(actionIcon, size: 20),
                      label: Text(actionLabel!, textAlign: TextAlign.center),
                    ),
                  ],
                  if (onSecondary != null && secondaryLabel != null)
                    TextButton(
                      onPressed: onSecondary,
                      style:
                          TextButton.styleFrom(foregroundColor: Colors.white),
                      child: Text(secondaryLabel!, textAlign: TextAlign.center),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionSleeves extends StatelessWidget {
  const _CollectionSleeves(this.glyph);

  final LibraryGlyph glyph;

  @override
  Widget build(BuildContext context) {
    final (start, end) = switch (glyph) {
      LibraryGlyph.liked => (const Color(0xFFFF7296), const Color(0xFFAB2281)),
      LibraryGlyph.downloads => (
          const Color(0xFF45D8CB),
          const Color(0xFF1571B7)
        ),
      LibraryGlyph.device => (const Color(0xFF66C8FF), const Color(0xFF3452D9)),
      LibraryGlyph.radio => (const Color(0xFFFF9879), const Color(0xFFBE3778)),
      LibraryGlyph.ytmusic => (
          const Color(0xFFFF766B),
          const Color(0xFFC22150)
        ),
      LibraryGlyph.soundcloud => (
          const Color(0xFFFFBF66),
          const Color(0xFFD94819)
        ),
      _ => (const Color(0xFFB895FF), const Color(0xFF6440D4)),
    };
    return SizedBox(
      width: 196,
      height: 144,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final side in [-1, 1])
            Transform.translate(
              offset: Offset(side * 35.0, -4),
              child: Transform.rotate(
                angle: side * .23,
                child: Container(
                  width: 102,
                  height: 102,
                  decoration: BoxDecoration(
                    color: (side < 0 ? start : end).withAlpha(90),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white24, width: .8),
                  ),
                ),
              ),
            ),
          Container(
            width: 116,
            height: 116,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(21),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [start, end],
              ),
              border: Border.all(color: Colors.white38, width: .8),
              boxShadow: [
                BoxShadow(
                  color: end.withAlpha(82),
                  blurRadius: 44,
                  spreadRadius: 4,
                ),
                const BoxShadow(
                  color: Colors.black26,
                  blurRadius: 18,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Center(
              child: LibraryIcon(glyph, size: 82, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
