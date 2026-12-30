import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/onboarding/onboarding_transition.dart';

void main() {
  Widget stage(bool done, {bool reduced = false}) => Directionality(
        textDirection: TextDirection.ltr,
        child: OnboardingTransition(
          onboardingDone: done,
          reduceMotion: reduced,
          intro: const Text('Intro'),
          home: const Text('Home'),
        ),
      );

  testWidgets('keeps both screen elements stable through the sweep',
      (tester) async {
    await tester.pumpWidget(stage(false));
    final intro = tester.element(find.text('Intro'));
    await tester.pumpWidget(stage(true));
    final home = tester.element(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 410));
    expect(tester.element(find.text('Intro')), same(intro));
    expect(tester.widget<IgnorePointer>(find.byType(IgnorePointer)).ignoring,
        isTrue);
    await tester.pump(const Duration(milliseconds: 520));
    expect(find.text('Intro'), findsNothing);
    expect(tester.element(find.text('Home')), same(home));
    expect(tester.widget<IgnorePointer>(find.byType(IgnorePointer)).ignoring,
        isFalse);
    expect(
        tester
            .widget<ScaleTransition>(find.byType(ScaleTransition))
            .scale
            .value,
        1);
  });

  testWidgets('returning users and reduced motion skip the sweep',
      (tester) async {
    await tester.pumpWidget(stage(true));
    expect(find.text('Intro'), findsNothing);
    await tester.pumpWidget(stage(false));
    await tester.pumpWidget(stage(true, reduced: true));
    expect(find.text('Intro'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('replay cancels an unfinished transition', (tester) async {
    await tester.pumpWidget(stage(false));
    await tester.pumpWidget(stage(true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(stage(false));
    await tester.pumpAndSettle();
    expect(find.text('Intro'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });
}
