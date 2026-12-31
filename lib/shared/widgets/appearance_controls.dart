import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';
import 'apple_x_settings.dart';
import 'expressive_settings_controls.dart';
import 'skift_luxury_switch.dart';

class AppearanceHeading extends StatelessWidget {
  const AppearanceHeading(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 9),
        child: Text(title, style: context.text.titleMedium),
      );
}

class AppearanceNote extends StatelessWidget {
  const AppearanceNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 0),
        child: Text(
          text,
          style: context.text.bodySmall?.copyWith(fontSize: 13, height: 1.35),
        ),
      );
}

class AppearanceGroup extends StatelessWidget {
  const AppearanceGroup({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => context.tokens.isMaterial3Expressive
      ? ExpressiveSettingsGroup(children: children)
      : context.tokens.isAppleX
          ? AppleXSettingsGroup(
              indent: 16,
              children: children,
            )
          : Material(
              color: context.settingsCardColor,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, child) in children.indexed) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: .5,
                        indent: 16,
                        color: context.settingsDividerColor,
                      ),
                    child,
                  ],
                ],
              ),
            );
}

class AppearanceToggle extends StatelessWidget {
  const AppearanceToggle(
    this.title,
    this.value,
    this.change, {
    this.hint,
    this.switchKey,
    super.key,
  });
  final Key? switchKey;
  final String title;
  final String? hint;
  final bool value;
  final ValueChanged<bool> change;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      return MergeSemantics(
        child: AppleXSettingsRow(
          title: title,
          subtitle: hint,
          showIcon: false,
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
    return MergeSemantics(
      child: InkWell(
        onTap: () => change(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.titleSmall?.copyWith(fontSize: 15),
                    ),
                    if (hint != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        hint!,
                        style: context.text.bodySmall?.copyWith(height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (context.tokens.isMaterial3Expressive)
                ExpressiveSettingsSwitch(
                    key: switchKey, value: value, onChanged: change)
              else
                SkiftLuxurySwitch(
                  key: switchKey,
                  value: value,
                  onChanged: change,
                  compact: true,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The thumb tracks the saved value, including changes made outside this page.
class AppearanceSegments<T extends Object> extends ConsumerWidget {
  const AppearanceSegments({
    required this.choices,
    required this.selected,
    required this.onChanged,
    required this.optionKey,
    this.title,
    super.key,
  });

  final Map<T, String> choices;
  final T selected;
  final ValueChanged<T> onChanged;
  final Key Function(T) optionKey;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduce =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
            MediaQuery.disableAnimationsOf(context);
    final index = choices.keys.toList().indexOf(selected);
    final count = choices.length;
    final label = context.text.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
      fontSize: 13,
      letterSpacing: -.15,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) AppearanceHeading(title!),
        LayoutBuilder(
          builder: (context, bounds) {
            final width = bounds.maxWidth / count;
            final scaled = MediaQuery.textScalerOf(context).scale(13);
            final longest =
                choices.values.fold(0, (n, s) => n > s.length ? n : s.length);
            if (width < 48 ||
                width < scaled * longest * .49 + 10 ||
                scaled > 23) {
              return AppearanceGroup(
                children: [
                  for (final entry in choices.entries)
                    AppearanceChoice(
                      key: optionKey(entry.key),
                      selected: selected == entry.key,
                      onTap: () => onChanged(entry.key),
                      child: Text(entry.value),
                    ),
                ],
              );
            }
            return Material(
              color: colors.ink.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedAlign(
                      alignment:
                          AlignmentDirectional(2 * index / (count - 1) - 1, 0),
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: FractionallySizedBox(
                        widthFactor: 1 / count,
                        heightFactor: 1,
                        child: Container(
                          margin: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: colors.isMaterial3Expressive
                                ? colors.accent
                                : dark
                                    ? Color.alphaBlend(
                                        colors.ink.withValues(alpha: .18),
                                        colors.canvas,
                                      )
                                    : Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow:
                                colors.isAppleX || colors.isMaterial3Expressive
                                    ? null
                                    : const [
                                        BoxShadow(
                                          color: Color(0x20000000),
                                          blurRadius: 4,
                                          offset: Offset(0, 1),
                                        ),
                                      ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final entry in choices.entries)
                        Expanded(
                          child: Semantics(
                            selected: selected == entry.key,
                            button: true,
                            child: InkWell(
                              key: optionKey(entry.key),
                              onTap: () => onChanged(entry.key),
                              borderRadius: BorderRadius.circular(22),
                              splashFactory: NoSplash.splashFactory,
                              highlightColor: Colors.transparent,
                              enableFeedback: false,
                              child: SizedBox(
                                height: 44,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        entry.value,
                                        style: label?.copyWith(
                                          color: selected == entry.key
                                              ? (colors.isMaterial3Expressive
                                                  ? colors.onAccent
                                                  : colors.ink)
                                              : colors.ink
                                                  .withValues(alpha: .74),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class AppearanceChoice extends StatelessWidget {
  const AppearanceChoice({
    required this.selected,
    required this.onTap,
    required this.child,
    super.key,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(child: child),
                const SizedBox(width: 10),
                SizedBox(
                  width: 22,
                  child: selected
                      ? Icon(
                          context.tokens.isAppleX
                              ? CupertinoIcons.check_mark
                              : Icons.check_rounded,
                          color: context.tokens.isAppleX
                              ? AppleXSettings.accent(context)
                              : context.tokens.accent,
                          size: 22,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      );
}

class AppearanceSwatches<T extends Object> extends StatelessWidget {
  const AppearanceSwatches({
    required this.choices,
    required this.selected,
    required this.onChanged,
    required this.optionKey,
    this.showLabels = true,
    super.key,
  });

  final Map<T, (String, Color)> choices;
  final T selected;
  final ValueChanged<T> onChanged;
  final Key Function(T) optionKey;
  final bool showLabels;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, bounds) {
          final count = choices.length;
          final minWidth =
              showLabels ? MediaQuery.textScalerOf(context).scale(13) * 5 : 44;
          final columns =
              bounds.maxWidth / count >= minWidth ? count : (count / 2).ceil();
          return Wrap(
            runSpacing: 10,
            children: [
              for (final entry in choices.entries)
                SizedBox(
                  width: bounds.maxWidth / columns,
                  child: Semantics(
                    selected: entry.key == selected,
                    button: true,
                    label: showLabels ? null : entry.value.$1,
                    child: InkWell(
                      key: optionKey(entry.key),
                      onTap: () => onChanged(entry.key),
                      splashFactory: NoSplash.splashFactory,
                      highlightColor: Colors.transparent,
                      child: Column(
                        children: [
                          Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            width: 36,
                            height: 36,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                width: 2,
                                color: selected == entry.key
                                    ? context.tokens.ink
                                    : Colors.transparent,
                              ),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: entry.value.$2,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          if (showLabels)
                            Text(
                              entry.value.$1,
                              textAlign: TextAlign.center,
                              style: context.text.labelMedium,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

/// A consistent music sample for comparing fonts, scale, colors and controls.
class AppearanceSample extends StatelessWidget {
  const AppearanceSample({
    this.tracks = 1,
    this.footer,
    this.font,
    this.showProgress = false,
    super.key,
  });

  final int tracks;
  final Widget? footer;
  final AppFontFamily? font;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final family = font ?? colors.fontFamily;
    const samples = [
      ('After Hours', 'Luna Park', 'city_pop', '3:42'),
      ('Night Drive', 'Eastbound', 'late_night', '4:08'),
      ('Slow Motion', 'Mira', 'slowed_reverb', '2:56'),
    ];
    final artSize = tracks == 1 ? 68.0 : 46.0;
    return Semantics(
      label: 'Music preview',
      container: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: ColoredBox(
          color: context.settingsCardColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (title, artist, cover, duration)
                  in samples.take(tracks))
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: tracks == 1 ? 15 : 10,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(artSize * .13),
                        child: Image.asset(
                          'assets/illustrations/mood_$cover.webp',
                          fit: BoxFit.cover,
                          alignment: Alignment.bottomRight,
                          height: artSize,
                          width: artSize,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: family.textStyle(
                                fontSize: tracks == 1 ? 18 : 15,
                                fontWeight: FontWeight.w700,
                                color: colors.ink,
                                letterSpacing: -.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: family.textStyle(
                                fontSize: 13,
                                color: colors.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (tracks == 1)
                        Icon(
                          Icons.play_circle_fill_rounded,
                          color: colors.accent,
                          size: 38,
                        )
                      else
                        Text(
                          duration,
                          style: family.textStyle(
                            fontSize: 12,
                            color: colors.inkMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              if (showProgress)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: LinearProgressIndicator(
                    value: .42,
                    color: colors.accent,
                    backgroundColor: context.settingsDividerColor,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              if (footer != null) footer!,
            ],
          ),
        ),
      ),
    );
  }
}
