import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/deck_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Finder control(String key) => find.byKey(Key('eq_full_$key'));

  Future<ProviderContainer> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const Scaffold(body: DeckScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sound_lab_tool_eq')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('eq_fullscreen_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eq_fullscreen')), findsOneWidget);
    return container;
  }

  testWidgets('relative fader drags, fine tuning, reset and return to EQ',
      (tester) async {
    final container = await open(tester);
    final band = control('graphic_2');
    double gain() => container.read(audioFxProvider).eqBands[2];
    expect(control('graphic_9'), findsOneWidget);
    final drag = await tester
        .startGesture(tester.getTopLeft(band) + const Offset(10, 100));
    await drag.moveBy(const Offset(0, -6));
    await tester.pump();
    expect(gain(), inInclusiveRange(.1, .6));
    await drag.moveBy(const Offset(74, -54));
    await tester.pump();
    final normal = gain();
    expect(normal, greaterThan(2));
    await drag.moveBy(const Offset(-40, 60));
    await drag.up();
    await tester.pumpAndSettle();
    expect(gain(), 0);
    expect(container.read(audioFxProvider).eqBands[3], 0);
    await tester.tap(control('fine'));
    await tester.pump();
    await tester.drag(band, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(gain(), closeTo(normal / 4, .1));
    await tester.tap(band);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(band);
    await tester.pumpAndSettle();
    expect(gain(), 0);
    await tester.tap(control('plus'));
    await tester.pumpAndSettle();
    expect(gain(), .1);
    await tester.tap(control('exit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eq_fullscreen_button')), findsOneWidget);
    expect(gain(), .1);
  });

  testWidgets('zoom, paging, auto preamp, tone and landscape', (tester) async {
    final container = await open(tester);
    final ctrl = container.read(audioFxProvider.notifier);
    await tester.tap(control('zoom'));
    await tester.pumpAndSettle();
    await tester.tap(control('next'));
    await tester.pumpAndSettle();
    expect(control('graphic_9'), findsOneWidget);
    ctrl.setGraphicBandCount(31);
    ctrl.setAutoPreamp(true);
    await tester.pumpAndSettle();
    await tester.drag(control('preamp'), const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(container.read(audioFxProvider).autoPreamp, isTrue);
    await tester.tap(control('preamp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use manual'));
    await tester.pumpAndSettle();
    await tester.drag(control('preamp'), const Offset(0, -30));
    await tester.pumpAndSettle();
    expect(container.read(audioFxProvider).preampDb, greaterThan(0));
    tester.view.physicalSize = const Size(780, 360);
    await tester.pumpAndSettle();
    await tester.tap(control('next'));
    await tester.pumpAndSettle();
    await tester.tap(control('next'));
    await tester.pumpAndSettle();
    await tester.drag(control('graphic_30'), const Offset(0, 20));
    await tester.pumpAndSettle();
    expect(
      container.read(audioFxProvider).activeGraphicGains.last,
      lessThan(0),
    );
    await tester.tap(control('tone'));
    await tester.pumpAndSettle();
    await tester.drag(control('Bass'), const Offset(0, -40));
    await tester.pumpAndSettle();
    expect(container.read(audioFxProvider).bassGainDb, greaterThan(0));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eq_fullscreen')), findsNothing);
  });

  testWidgets('parametric gain edits respect band type and enabled state',
      (tester) async {
    final container = await open(tester);
    final ctrl = container.read(audioFxProvider.notifier);
    ctrl.setEqMode(EqMode.parametric);
    final bands = container.read(audioFxProvider).parametricBands;
    ctrl.updateParametricBand(
      bands[1].id,
      bands[1].copyWith(type: ParametricFilterType.notch),
    );
    ctrl.updateParametricBand(bands[2].id, bands[2].copyWith(enabled: false));
    await tester.pumpAndSettle();
    for (final b in bands.take(3)) {
      await tester.drag(control(b.id), const Offset(0, -40));
      await tester.pumpAndSettle();
    }
    final updated = container.read(audioFxProvider).parametricBands;
    expect(updated[0].gainDb, greaterThan(0));
    expect(updated[1].gainDb, 0);
    expect(updated[2].enabled, isFalse);
  });

  testWidgets('small screens support numeric entry and presets in place',
      (tester) async {
    final container = await open(tester);
    tester.view.physicalSize = const Size(320, 600);
    await tester.pumpAndSettle();
    expect(control('next'), findsOneWidget);
    await tester.tap(control('value'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('studio_param_input_field')),
      '-3.4',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(container.read(audioFxProvider).eqBands.first, -3.4);
    await tester.tap(control('presets'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eq_preset_option_custom')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(control('graphic_0'), findsOneWidget);
  });
}
