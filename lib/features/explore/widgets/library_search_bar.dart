import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/apple_x_settings.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';

/// Library search bar styled after [SettingsSearchBar] while preserving the
/// compact 42px Library height.
class LibrarySearchBar extends StatefulWidget {
  const LibrarySearchBar({
    super.key,
    required this.hintText,
    required this.onChanged,
    this.controller,
    this.containerKey,
    this.iconKey,
    this.inputKey,
    this.clearKey,
    this.height = 42,
    this.onSubmitted,
  });

  final String hintText;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final Key? containerKey;
  final Key? iconKey;
  final Key? inputKey;
  final Key? clearKey;
  final double height;
  final ValueChanged<String>? onSubmitted;

  @override
  State<LibrarySearchBar> createState() => _LibrarySearchBarState();
}

class _LibrarySearchBarState extends State<LibrarySearchBar> {
  final FocusNode _focusNode = FocusNode();
  TextEditingController? _ownedController;

  TextEditingController get _controller =>
      widget.controller ?? (_ownedController ??= TextEditingController());

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = TextEditingController();
    }
    _focusNode.addListener(_handleFocusChanged);
  }

  @override
  void didUpdateWidget(covariant LibrarySearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      if (oldWidget.controller == null && widget.controller != null) {
        _ownedController?.dispose();
        _ownedController = null;
      } else if (oldWidget.controller != null && widget.controller == null) {
        _ownedController = TextEditingController();
      }
    }
  }

  void _handleFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChanged)
      ..dispose();
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final minx = tokens.isMinxM3e;
    final apple = tokens.isAppleX;
    final muted = dark ? const Color(0xFFADADB5) : const Color(0xFF65656E);
    final accent = apple ? AppleXSettings.accent(context) : tokens.accent;
    final radius = BorderRadius.circular(minx || apple ? 99 : 20);
    final style = context.text.bodyMedium?.copyWith(
      color: tokens.ink,
      fontSize: 13.5,
      fontWeight: FontWeight.w400,
      letterSpacing: -0.2,
    );
    final hintStyle = style?.copyWith(color: muted);
    final focused = _focusNode.hasFocus;

    return Material(
      key: widget.containerKey,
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
        onTap: () => _focusNode.requestFocus(),
        excludeFromSemantics: true,
        canRequestFocus: false,
        child: SizedBox(
          height: widget.height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(width: 12),
              Icon(
                apple ? CupertinoIcons.search : Icons.search_rounded,
                key: widget.iconKey,
                color: muted,
                size: 18,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: TextField(
                  key: widget.inputKey,
                  controller: _controller,
                  focusNode: _focusNode,
                  maxLines: 1,
                  textAlignVertical: TextAlignVertical.center,
                  textInputAction: TextInputAction.search,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  style: style,
                  cursorColor: accent,
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    hintStyle: hintStyle,
                    isCollapsed: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder: (context, value, _) {
                  if (value.text.isEmpty) {
                    return const SizedBox(width: 12);
                  }
                  return IconButton(
                    key: widget.clearKey,
                    tooltip: 'Clear search',
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      apple
                          ? CupertinoIcons.xmark_circle_fill
                          : Icons.cancel_rounded,
                      size: 18,
                      color: muted,
                    ),
                    constraints: BoxConstraints.tightFor(
                      width: widget.height - 6,
                      height: widget.height,
                    ),
                    onPressed: () {
                      _controller.clear();
                      widget.onChanged('');
                      _focusNode.requestFocus();
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
