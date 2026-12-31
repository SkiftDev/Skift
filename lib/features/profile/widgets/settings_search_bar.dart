import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/apple_x_settings.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';

/// The shortcut and the editable field use the same geometry on both routes.
class SettingsSearchBar extends StatelessWidget {
  const SettingsSearchBar.shortcut({super.key, required VoidCallback onTap})
      : open = onTap,
        controller = null,
        focusNode = null,
        autofocus = false;

  const SettingsSearchBar.field({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.autofocus,
  }) : open = null;

  final VoidCallback? open;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final minx = tokens.isMinxM3e;
    final muted = dark ? const Color(0xFFADADB5) : const Color(0xFF65656E);
    final apple = tokens.isAppleX;
    final accent = apple ? AppleXSettings.accent(context) : tokens.accent;
    final radius = BorderRadius.circular(minx || apple ? 99 : 20);
    final style = context.text.bodyMedium?.copyWith(
      color: tokens.ink,
      fontSize: tokens.isClassic ? 17 : 15.5,
      fontWeight: FontWeight.w400,
      letterSpacing: -0.2,
    );
    final hintStyle = style?.copyWith(color: muted);
    final focused = focusNode?.hasFocus ?? false;
    return Material(
      color: minx
          ? MinxPalette.groupedSurface(context)
          : dark
              ? Colors.white.withAlpha(26)
              : const Color(0x19767680),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: focused
            ? BorderSide(color: accent.withAlpha(170))
            : minx
                ? BorderSide(
                    color: MinxPalette.glassBorder(context),
                    width: .75,
                  )
                : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: open ?? () => focusNode!.requestFocus(),
        excludeFromSemantics: open == null,
        canRequestFocus: open != null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: tokens.isClassic ? 54 : 44),
          child: Row(
            children: [
              const SizedBox(width: 12),
              Icon(
                apple ? CupertinoIcons.search : Icons.search_rounded,
                color: muted,
                size: 21,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: open != null
                    ? Text('Search settings', style: hintStyle)
                    : TextField(
                        key: const Key('app_settings_search_input'),
                        controller: controller,
                        focusNode: focusNode,
                        autofocus: autofocus,
                        textInputAction: TextInputAction.search,
                        style: style,
                        cursorColor: accent,
                        decoration: InputDecoration(
                          hintText: 'Search settings',
                          hintStyle: hintStyle,
                          isCollapsed: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
              ),
              if (controller?.text.isNotEmpty ?? false)
                IconButton(
                  key: const Key('app_settings_search_clear_btn'),
                  tooltip: 'Clear search',
                  icon: Icon(
                    apple
                        ? CupertinoIcons.xmark_circle_fill
                        : Icons.cancel_rounded,
                    size: 19,
                    color: muted,
                  ),
                  constraints:
                      const BoxConstraints.tightFor(width: 44, height: 44),
                  onPressed: () {
                    controller!.clear();
                    focusNode!.requestFocus();
                  },
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}
