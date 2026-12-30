import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import 'apple_x_settings.dart';
import 'jigg_icon.dart';
import 'skift_luxury_switch.dart';

/// One continuous list keeps even distant search targets mounted for ensureVisible.
class AudioSettingsPage extends StatelessWidget {
  const AudioSettingsPage({
    required this.title,
    required this.closeLabel,
    required this.pageKey,
    required this.children,
    super.key,
  });

  final String title;
  final String closeLabel;
  final Key pageKey;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    return Scaffold(
      key: pageKey,
      backgroundColor:
          colors.isAppleX ? AppleXSettings.canvas(context) : colors.canvas,
      appBar: colors.isAppleX
          ? AppleXSettingsHeader(
              title: title,
              closeLabel: closeLabel,
              onClose: () => Navigator.of(context).maybePop(),
            )
          : AppBar(
              backgroundColor: colors.canvas,
              foregroundColor: colors.ink,
              centerTitle: true,
              titleSpacing: 8,
              actions: const [SizedBox(width: 48)],
              leading: Semantics(
                label: closeLabel,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
              title: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  style: context.text.titleLarge
                      ?.copyWith(fontSize: 19, fontWeight: FontWeight.w700),
                ),
              ),
            ),
      body: SafeArea(
        top: false,
        child: ListView(
          physics: SkiftScrollPhysics.sheet,
          padding: colors.isAppleX
              ? const EdgeInsets.fromLTRB(18, 0, 18, 36)
              : const EdgeInsets.fromLTRB(14, 0, 14, 36),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Audio controls are also embedded in provider sheets with their own styling.
bool _inAppleXSettings(BuildContext context) =>
    context.tokens.isAppleX &&
    context.findAncestorWidgetOfExactType<AudioSettingsPage>() != null;

class AudioSection extends StatelessWidget {
  const AudioSection(
    this.title,
    this.icon, {
    required this.children,
    this.action,
    this.onSheet = false,
    super.key,
  });
  final String title;
  final IconData icon;
  final Widget? action;
  final bool onSheet;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (_inAppleXSettings(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: AppleXSettingsLabel(title)),
                if (action != null) action!,
              ],
            ),
            if (action == null) const SizedBox(height: 8),
            AppleXSettingsGroup(
              indent: 14,
              children: [
                for (final item in children)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: item,
                  ),
              ],
            ),
          ],
        ),
      );
    }
    final colors = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Material(
        color: onSheet ? Colors.transparent : context.settingsCardColor,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, action == null ? 14 : 4, 14, 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, color: colors.accent, size: 21),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: context.text.titleLarge?.copyWith(
                          fontSize: 18,
                          letterSpacing: -.35,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (action != null) action!,
                ],
              ),
              if (action == null) const SizedBox(height: 3),
              for (final (i, item) in children.indexed) ...[
                if (i > 0)
                  Divider(
                    color: context.settingsDividerColor,
                    thickness: .6,
                    height: 1,
                  ),
                item,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class AudioRow extends StatelessWidget {
  const AudioRow(
    this.title, {
    this.detail,
    this.leading,
    this.trailing,
    this.onTap,
    super.key,
  });
  final String title;
  final String? detail;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (_inAppleXSettings(context)) {
      return AppleXSettingsRow(
        title: title,
        subtitle: detail,
        leading: leading,
        showIcon: false,
        trailing: trailing,
        onTap: onTap,
        horizontalPadding: 0,
      );
    }
    return InkWell(
      onTap: onTap,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.text.titleSmall
                        ?.copyWith(fontSize: 15, height: 1.26),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      detail!,
                      style: context.text.bodySmall
                          ?.copyWith(fontSize: 12.5, height: 1.32),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
  }
}

class AudioToggle extends ConsumerWidget {
  const AudioToggle(
    this.title,
    this.value,
    this.onChanged, {
    this.detail,
    this.master = false,
    this.leading,
    this.switchKey,
    super.key,
  });
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? detail;
  final bool master;
  final Widget? leading;
  final Key? switchKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void change(bool next) {
      onChanged(next);
      JiggFeedback.playToggle(ref, enabled: next, isSoundsMasterToggle: master);
    }

    return MergeSemantics(
      child: AudioRow(
        title,
        detail: detail,
        leading: leading,
        onTap: () => change(!value),
        trailing: SkiftLuxurySwitch(
          key: switchKey,
          value: value,
          onChanged: change,
          compact: true,
        ),
      ),
    );
  }
}

/// A labelled scale for short, discrete settings. Long labels reflow into a list.
class AudioScale<T extends Object> extends StatelessWidget {
  const AudioScale({
    required this.choices,
    required this.value,
    required this.onChanged,
    required this.optionKey,
    this.title,
    this.detail,
    this.preview,
    super.key,
  });
  final String? title;
  final String? detail;
  final Widget? preview;
  final Map<T, String> choices;
  final T value;
  final ValueChanged<T> onChanged;
  final Key Function(T) optionKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final labelStyle =
        context.text.labelLarge?.copyWith(fontSize: 13, letterSpacing: -.1);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Text(
              title!,
              style: _inAppleXSettings(context)
                  ? context.text.titleSmall?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    )
                  : context.text.titleSmall?.copyWith(fontSize: 15),
            ),
          if (preview != null) preview!,
          LayoutBuilder(
            builder: (context, bounds) {
              final cell = bounds.maxWidth / choices.length;
              final longest = choices.values
                  .fold(0, (n, label) => label.length > n ? label.length : n);
              final scale = MediaQuery.textScalerOf(context).scale(13);
              final stacked = cell < 44 || cell < scale * longest * .55 + 8;
              Widget option(T item, String name) {
                final selected = item == value;
                final dot = Container(
                  width: selected ? 13 : 8,
                  height: selected ? 13 : 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? colors.accent : context.settingsCardColor,
                    border:
                        selected ? null : Border.all(color: colors.inkMuted),
                  ),
                );
                final label = Text(
                  name,
                  style: labelStyle?.copyWith(
                    color: selected ? colors.accent : colors.ink,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                );
                return Semantics(
                  checked: selected,
                  inMutuallyExclusiveGroup: true,
                  child: InkWell(
                    key: optionKey(item),
                    onTap: () => onChanged(item),
                    splashFactory: NoSplash.splashFactory,
                    highlightColor: Colors.transparent,
                    child: stacked
                        ? Container(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: Row(
                              children: [
                                SizedBox(width: 22, child: Center(child: dot)),
                                const SizedBox(width: 8),
                                Expanded(child: label),
                              ],
                            ),
                          )
                        : Column(
                            children: [
                              SizedBox(height: 30, child: Center(child: dot)),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: label,
                                ),
                              ),
                            ],
                          ),
                  ),
                );
              }

              if (stacked) {
                return Column(
                  children: [
                    for (final entry in choices.entries)
                      option(entry.key, entry.value),
                  ],
                );
              }
              return Stack(
                children: [
                  Positioned(
                    top: 14,
                    left: cell / 2,
                    right: cell / 2,
                    child: ColoredBox(
                      color: context.settingsDividerColor,
                      child: const SizedBox(height: 2),
                    ),
                  ),
                  Row(
                    children: [
                      for (final entry in choices.entries)
                        Expanded(child: option(entry.key, entry.value)),
                    ],
                  ),
                ],
              );
            },
          ),
          if (detail != null)
            Text(
              detail!,
              style: context.text.bodySmall?.copyWith(height: 1.35),
            ),
        ],
      ),
    );
  }
}
