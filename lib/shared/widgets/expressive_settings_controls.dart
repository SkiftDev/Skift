import 'package:material_ui/material_ui.dart';
import 'minx_m3e_kit.dart';

class ExpressiveSettingsGroup extends StatelessWidget {
  const ExpressiveSettingsGroup({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final fill = Color.alphaBlend(
      (dark ? Colors.white : Colors.black).withValues(alpha: dark ? .05 : .045),
      MinxPalette.canvas(context),
    );
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: [
          for (var i = 0; i < children.length; i++)
            Material(
              color: fill,
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(i == 0 ? 20 : 4),
                bottom: Radius.circular(i == children.length - 1 ? 20 : 4),
              ),
              child: children[i],
            ),
        ]);
  }
}

class ExpressiveSettingsLabel extends StatelessWidget {
  const ExpressiveSettingsLabel(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 16),
        child: Text(label,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: MinxPalette.expressivePrimary(context))),
      );
}

class ExpressiveSettingsSwitch extends StatelessWidget {
  const ExpressiveSettingsSwitch(
      {super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Switch(
        value: value,
        onChanged: onChanged,
        activeTrackColor: MinxPalette.expressivePrimary(context),
        thumbIcon: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Icon(Icons.check_rounded)
                : null),
      );
}
