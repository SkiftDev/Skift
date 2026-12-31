import 'package:material_ui/material_ui.dart';

/// Limits the dashboard's controls to the Classic tool pages.
class ClassicLabStyle extends InheritedWidget {
  const ClassicLabStyle({
    required this.accent,
    required this.still,
    required super.child,
    super.key,
  });

  final Color accent;
  final bool still;

  static ClassicLabStyle? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ClassicLabStyle>();

  @override
  bool updateShouldNotify(ClassicLabStyle oldWidget) =>
      oldWidget.accent != accent || oldWidget.still != still;
}
