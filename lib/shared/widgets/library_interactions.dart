import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/skift_providers.dart';

/// Scopes page and dialog motion to Library entry points. Other callers of
/// the same screens keep their existing navigation transitions.
class LibraryInteractions extends ConsumerWidget {
  const LibraryInteractions({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduced =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion));
    return _MotionScope(
      reduced: reduced || MediaQuery.disableAnimationsOf(context),
      child: child,
    );
  }

  static PageRoute<void>? route(
    BuildContext context,
    RoutePageBuilder page, {
    bool fullscreenDialog = false,
  }) {
    final scope = context.getInheritedWidgetOfExactType<_MotionScope>();
    if (scope == null) return null;
    return PageRouteBuilder<void>(
      transitionDuration:
          scope.reduced ? Duration.zero : const Duration(milliseconds: 360),
      reverseTransitionDuration:
          scope.reduced ? Duration.zero : const Duration(milliseconds: 280),
      fullscreenDialog: fullscreenDialog,
      pageBuilder: (context, animation, secondary) => LibraryInteractions(
        child: page(context, animation, secondary),
      ),
      transitionsBuilder: (context, animation, _, child) {
        if (scope.reduced) return child;
        final t = const Cubic(0.24, 0.02, 0.16, 1).transform(animation.value);
        final direction =
            Directionality.of(context) == TextDirection.rtl ? -1 : 1;
        return FractionalTranslation(
          key: const Key('library_page_entry'),
          translation: fullscreenDialog
              ? Offset(0, 0.1 * (1 - t))
              : Offset(direction * 0.16 * (1 - t), 0),
          child: Opacity(
            opacity: const Interval(0, 0.86).transform(t),
            child: child,
          ),
        );
      },
    );
  }

  static bool reduceMotionOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_MotionScope>()?.reduced ??
      MediaQuery.disableAnimationsOf(context);

  static RouteTransitionsBuilder? modalTransition(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_MotionScope>();
    if (scope == null) return null;
    if (scope.reduced) return (_, __, ___, child) => child;
    return (_, animation, __, child) {
      final t = Curves.easeOutCubic.transform(animation.value);
      final panel = Transform.translate(
        offset: Offset(0, 16 * (1 - t)),
        child: Transform.scale(scale: 0.965 + 0.035 * t, child: child),
      );
      return Opacity(opacity: t, child: panel);
    };
  }

  static Future<T?> dialog<T>({
    required BuildContext context,
    required WidgetBuilder builder,
  }) {
    final transition = modalTransition(context);
    if (transition == null) {
      return showDialog<T>(context: context, builder: builder);
    }
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 260),
      transitionBuilder: transition,
      pageBuilder: (_, __, ___) => SafeArea(child: Builder(builder: builder)),
    );
  }
}

class _MotionScope extends InheritedWidget {
  const _MotionScope({required this.reduced, required super.child});
  final bool reduced;

  @override
  bool updateShouldNotify(_MotionScope oldWidget) =>
      reduced != oldWidget.reduced;
}
