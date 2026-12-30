import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/audio/skift_eq_codec.dart';
import 'package:skift_app/core/audio/sound_lab_telemetry.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/deck_screen.dart';
import 'package:skift_app/features/deck/widgets/native_eq_response_painter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/native-response');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late SoundLabTelemetry lab;
  var count = 0;
  final data = Float64List(1029)
    ..fillRange(0, 512, 6)
    ..fillRange(512, 1024, -3)
    ..[1024] = 48000
    ..[1025] = 96000
    ..[1026] = -1;
  setUp(() {
    TestWidgetsFlutterBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    count = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getLabFrame');
      count++;
      return {
        'token': 'rev1',
        if (call.arguments['token'] == null) 'response': data,
        'gr': count.toDouble(),
        'overload': true,
      };
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  Widget view({bool enabled = true, bool shown = true}) => ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: shown,
              child: SoundLabSession(
                channel: channel,
                enabled: enabled,
                child: Builder(
                  builder: (context) {
                    lab = SoundLabSession.of(context);
                    return const Column(
                      children: [
                        SizedBox(
                          height: 160,
                          child: NativeEqGraph(accent: Colors.teal),
                        ),
                        LabLimiterMeter(accent: Colors.teal),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('separate volume is bound to the active Bluetooth port',
      (tester) async {
    int? port = 42;
    var independent = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setIndependentVolume') {
        expect(call.arguments['port'], port);
        independent = call.arguments['enabled'] == true;
        return true;
      }
      return {
        if (port != null) 'bluetoothPort': port,
        'independentVolume': independent,
      };
    });
    await tester.pumpWidget(view());
    await tester.pump();
    expect(lab.bluetooth.value, (port: 42, independent: false));
    expect(await lab.setIndependentVolume(42, true), isTrue);
    await tester.pump(const Duration(milliseconds: 33));
    expect(lab.bluetooth.value, (port: 42, independent: true));
    port = null;
    await tester.pump(const Duration(milliseconds: 33));
    expect(lab.bluetooth.value, isNull);
    expect(await lab.setIndependentVolume(42, true), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'native graph maps both 512-point channels, caches geometry and isolates GR',
      (tester) async {
    await tester.pumpWidget(view());
    await tester.pump();
    final paint = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is NativeEqResponsePainter,
    );
    final graph = tester.widget<CustomPaint>(paint);
    final painter = graph.painter! as NativeEqResponsePainter;
    final c = painter.cache;
    final rect = EqPlot.bounds(tester.getSize(paint));
    expect(c.x.length, 512);
    expect(c.x.first, rect.left);
    expect(c.x.last, closeTo(rect.right, 1e-6));
    expect(EqPlot.frequency(rect, EqPlot.x(rect, 125)), closeTo(125, 1e-6));
    expect(c.left.getBounds().top, closeTo(EqPlot.y(rect, 6), .01));
    expect(c.right.getBounds().top, closeTo(EqPlot.y(rect, -3), .01));
    expect(lab.readout.value!.processingRate, 96000);
    expect(find.byKey(const Key('lab_gr_boundary')), findsOneWidget);
    final first = lab.curve.value;
    await tester.pump(const Duration(milliseconds: 33));
    expect(lab.meter.value, (reduction: 2.0, overload: true));
    expect(lab.curve.value, same(first));
    expect(tester.widget<CustomPaint>(paint), same(graph));
    lab.curve.value = Float64List.fromList(data)..[0] = 12;
    await tester.pump();
    expect(c.left.getBounds().top, closeTo(EqPlot.y(rect, 12), .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('limiter polls only on a resumed, current and visible EQ route',
      (tester) async {
    await tester.pumpWidget(view(enabled: false));
    expect(count, 0);
    await tester.pumpWidget(view());
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
    expect(count, 31);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      nav.push<void>(MaterialPageRoute(builder: (_) => const SizedBox())),
    );
    await tester.pumpAndSettle();
    Future<void> checkStopped() async {
      final last = count;
      expect(lab.running, isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(count, last);
    }

    await checkStopped();
    nav.pop();
    await tester.pumpAndSettle();
    expect(lab.running, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await checkStopped();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(lab.running, isTrue);
    await tester.pumpWidget(view(shown: false));
    await checkStopped();
    await tester.pumpWidget(view());
    await tester.pumpWidget(const SizedBox());
    await checkStopped();
  });

  testWidgets('late telemetry cannot reach a disposed graph', (tester) async {
    final pending = Completer<Object?>();
    messenger.setMockMethodCallHandler(channel, (_) => pending.future);
    await tester.pumpWidget(view());
    await tester.pumpWidget(const SizedBox());
    pending.complete({'response': data, 'gr': 2.0});
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(lab.running, isFalse);
  });

  testWidgets(
      'continuous drag sends the final gain after a slow platform reply',
      (tester) async {
    final pending = Completer<bool>();
    final sent = <double>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call.arguments['preampDb'] as double);
      return pending.future;
    });
    final dsp = SkiftSoundLabDsp(channel: channel);
    final result = Future.wait([
      for (var i = -24; i <= 24; i++)
        dsp.updateParams(
          AudioFxState(preampDb: i.toDouble()),
          isLiveTrack: false,
        ),
    ]);
    await tester.pump();
    expect(sent, [-24]);
    pending.complete(true);
    await tester.pump();
    expect(await result, everyElement(isTrue));
    expect(sent, [-24, 24]);
  });

  testWidgets(
      'Graphic and Parametric editors switch in both directions and retain layout',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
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
    await tester.tap(find.byKey(const Key('eq_band_count_31')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Parametric (PEQ)'));
    await tester.pumpAndSettle();
    expect(container.read(audioFxProvider).eqMode, EqMode.parametric);
    expect(find.byKey(const Key('skift_eq_parametric_editor')), findsOneWidget);
    await tester.tap(find.text('Graphic (31B)'));
    await tester.pumpAndSettle();
    expect(container.read(audioFxProvider).eqMode, EqMode.graphic);
    expect(find.byKey(const Key('skift_eq_graphic_31b_deck')), findsOneWidget);
  });

  testWidgets(
      'preset sheet exports both Android documents and picks an array entry',
      (tester) async {
    const share = MethodChannel('com.skift.app/share');
    final saved = <bool, String>{};
    messenger.setMockMethodCallHandler(share, (call) async {
      expect(call.method, 'saveEqPreset');
      saved[call.arguments['json'] as bool] = call.arguments['text'] as String;
      return 'file';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(share, null));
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
    Future<void> press(String id) async {
      final button = find.byKey(Key(id));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await press('sound_lab_tool_eq');
    await press('eq_import_export_button');
    await tester.enterText(
      find.byKey(const Key('skift_eq_import_text_field')),
      'not a preset',
    );
    await press('skift_eq_import_apply_btn');
    expect(find.textContaining('No preset found'), findsOneWidget);
    expect(container.read(audioFxProvider).eqPreset, EqPreset.flat);
    await press('lab_save_json');
    await press('lab_save_apo');
    expect(saved.keys, containsAll([true, false]));
    for (final text in saved.values) {
      expect(SkiftEqCodec.parseAny(text), isNotEmpty);
    }
    final raw = File('test/fixtures/eq/eq_preset.json').readAsStringSync();
    await tester.enterText(
      find.byKey(const Key('skift_eq_import_text_field')),
      raw,
    );
    await press('skift_eq_import_apply_btn');
    final preset = SkiftEqCodec.parseAny(raw).last;
    await tester.tap(find.text(preset.name));
    await tester.pumpAndSettle();
    expect(container.read(audioFxProvider).preampDb, -12);
    // A second export from the same sheet must reflect the imported preset.
    await press('lab_save_json');
    expect(SkiftEqCodec.parseAny(saved[true]!).single.preampDb, -12);
    await press('lab_export_full_eq_file');
    expect(
      SkiftEqCodec.parseFullEqualizerJson(saved[true]!)!.current.preampDb,
      -12,
    );
    await tester.pump(const Duration(milliseconds: 300));
  });
}
