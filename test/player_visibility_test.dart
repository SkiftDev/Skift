import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/features/player/player_visibility.dart';

void main() {
  testWidgets('nested routes and a drawer only animate the visible layer',
      (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    final drawer = ValueNotifier(false);
    final audio = ValueNotifier(Duration.zero);
    final track = ValueNotifier('first');
    final stageSamples = <Duration>[];
    final drawerSamples = <Duration>[];
    var ticks = 0;
    var drawerTicks = 0;

    Widget probe(
      ValueListenable<Duration> source,
      List<Duration> samples,
      VoidCallback onTick,
    ) {
      return ValueListenableBuilder(
        valueListenable: source,
        builder: (_, value, __) {
          samples.add(value);
          return _Probe(onTick);
        },
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [PlayerRouteObserver()],
        home: ListenableBuilder(
          listenable: Listenable.merge([drawer, track]),
          builder: (_, __) => PlayerVisibility(
            position: audio,
            trackId: track.value,
            drawerOpen: drawer.value,
            stage: Builder(
              builder: (context) => probe(
                PlayerVisibility.positionOf(context, audio),
                stageSamples,
                () => ticks++,
              ),
            ),
            drawers: drawer.value
                ? Builder(
                    builder: (context) => probe(
                      PlayerVisibility.positionOf(context, audio),
                      drawerSamples,
                      () => drawerTicks++,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );

    const frame = Duration(milliseconds: 20);
    await tester.pump(frame);
    expect(ticks, greaterThan(0));
    drawer.value = true;
    await tester.pump();
    final coveredTicks = ticks;
    final coveredSamples = stageSamples.length;
    audio.value = const Duration(seconds: 2);
    await tester.pump(frame);
    expect(ticks, coveredTicks);
    expect(stageSamples, hasLength(coveredSamples));
    expect(drawerSamples.last, audio.value);
    expect(drawerTicks, greaterThan(0));

    final nav = navigator.currentState!;
    nav.push<void>(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, __, ___) => const SizedBox.expand(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final frozenDrawer = drawerTicks;
    showDialog<void>(
      context: nav.overlay!.context,
      builder: (_) => const AlertDialog(),
    );
    await tester.pump();
    audio.value = const Duration(seconds: 20);
    await tester.pump(const Duration(seconds: 1));
    nav.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(ticks, coveredTicks);
    expect(drawerTicks, frozenDrawer);
    expect(drawerSamples.last, const Duration(seconds: 2));
    expect(stageSamples.last, Duration.zero);

    nav.pop();
    await tester.pump();
    expect(drawerSamples.last, audio.value);
    await tester.pump(frame);
    expect(drawerTicks, greaterThan(frozenDrawer));
    expect(ticks, coveredTicks);

    track.value = 'second';
    audio.value = const Duration(seconds: 1);
    await tester.pump();
    expect(stageSamples.last, audio.value);
    audio.value = const Duration(seconds: 4);
    await tester.pump();
    expect(stageSamples.last, const Duration(seconds: 1));
    drawer.value = false;
    await tester.pump();
    expect(stageSamples.last, audio.value);
    await tester.pump(frame);
    expect(ticks, greaterThan(coveredTicks));
    await tester.pumpWidget(const SizedBox.shrink());
    drawer.dispose();
    audio.dispose();
    track.dispose();
  });

  test('disc uses audio delta once, including seeks, pauses and track changes',
      () {
    final anchor = DiscPlaybackAnchor();
    double? sample(
      bool visible,
      int ms, {
      String track = 'a',
      double speed = 2,
    }) =>
        anchor.update(
          visible: visible,
          trackId: track,
          position: Duration(milliseconds: ms),
          angle: 1.5,
          radiansPerSecond: speed,
        );
    expect(sample(true, 100), isNull);
    expect(sample(false, 100), isNull);
    expect(sample(false, 900), isNull);
    expect(sample(true, 1350), closeTo(4.0, 1e-8));
    expect(sample(true, 1450), isNull);
    sample(false, 1500);
    expect(sample(true, 1500), 1.5);
    sample(false, 2000);
    expect(sample(true, 500), closeTo(2 * math.pi - 1.5, 1e-8));
    sample(false, 500);
    expect(sample(true, 2000, track: 'b'), 4.0);
    sample(false, 500);
    expect(sample(true, 2000, speed: 0), 1.5);
  });
}

class _Probe extends StatefulWidget {
  const _Probe(this.onTick);
  final VoidCallback onTick;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with SingleTickerProviderStateMixin {
  late final AnimationController controller;

  @override
  void initState() {
    super.initState();
    controller =
        AnimationController(vsync: this, duration: const Duration(seconds: 1))
          ..addListener(widget.onTick)
          ..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
