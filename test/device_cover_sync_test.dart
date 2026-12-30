import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/widgets/device_library_section.dart';
import 'package:skift_app/shared/widgets/skift_skeleton.dart';
import 'package:skift_app/shared/widgets/track_artwork.dart';

void main() {
  Widget host(Widget child, {bool still = false}) => MaterialApp(
        theme: SkiftTheme.dark(),
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Center(child: child),
        ),
      );

  testWidgets(
      'Device sync arrows follow their direction and stop for reduced motion',
      (tester) async {
    const icon = AnimatedCoverSyncSvg(size: 16, color: Colors.white);
    await tester.pumpWidget(host(icon));
    final turns = tester
        .widget<RotationTransition>(find.byType(RotationTransition))
        .turns;
    final start = turns.value;
    await tester.pump(const Duration(milliseconds: 250));
    expect(turns.value, closeTo(start - .2, .001));
    await tester.pumpWidget(host(icon, still: true));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('Pending artwork keeps its size and stops on missing cover',
      (tester) async {
    const pending = TrackArtwork(
        imageUrl: '',
        seed: 1,
        size: 42,
        deviceCover: true,
        isLoadingCover: true);
    await tester.pumpWidget(host(pending));
    expect(tester.getSize(find.byType(SkiftShimmer)), const Size.square(42));
    await tester.pumpWidget(host(pending, still: true));
    expect(find.byType(SkiftShimmer), findsNothing);
    expect(find.byType(SkeletonBox), findsOneWidget);
    await tester.pumpWidget(host(const TrackArtwork(
        imageUrl: '', seed: 1, size: 42, deviceCover: true)));
    await tester.pumpAndSettle();
    expect(find.byType(SkeletonBox), findsNothing);
    expect(tester.getSize(find.byType(TrackArtwork)), const Size.square(42));
  });

  testWidgets(
      'Device file stays covered until decoded and remains visible on refresh',
      (tester) async {
    Widget artwork(bool pending) => host(TrackArtwork(
          imageUrl: '',
          seed: 1,
          size: 42,
          deviceCover: true,
          isLoadingCover: pending,
          localPath: 'assets/illustrations/mood_city_pop.webp',
        ));
    await tester.runAsync(() async {
      await tester.pumpWidget(artwork(false));
      expect(find.byType(SkiftShimmer), findsOneWidget);
      final image = tester.widget<Image>(find.byType(Image));
      await precacheImage(image.image, tester.element(find.byType(Image)))
          .timeout(const Duration(seconds: 5));
    });
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    expect(find.byType(SkiftShimmer), findsNothing);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    await tester.pumpWidget(artwork(true));
    expect(find.byType(SkiftShimmer), findsNothing);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
  });
}
