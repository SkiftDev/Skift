import 'package:material_ui/material_ui.dart';

/// Preserve the grouped card's outline while only building rows in the
/// viewport and scroll cache. Only the first and last rows need clipping.
class LibraryTrackSliver extends StatelessWidget {
  const LibraryTrackSliver({
    super.key,
    required this.decoration,
    required this.itemCount,
    required this.itemBuilder,
  });

  final BoxDecoration decoration;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final radius = decoration.borderRadius?.resolve(Directionality.of(context));
    return DecoratedSliver(
      decoration: decoration,
      sliver: SliverPadding(
        padding: decoration.padding,
        sliver: SliverList.builder(
          itemCount: itemCount,
          itemBuilder: (context, index) {
            final row = itemBuilder(context, index);
            final first = index == 0;
            final last = index == itemCount - 1;
            if (radius == null || (!first && !last)) return row;
            return ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: first ? radius.topLeft : Radius.zero,
                topRight: first ? radius.topRight : Radius.zero,
                bottomLeft: last ? radius.bottomLeft : Radius.zero,
                bottomRight: last ? radius.bottomRight : Radius.zero,
              ),
              child: row,
            );
          },
        ),
      ),
    );
  }
}
