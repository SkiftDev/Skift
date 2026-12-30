import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/autoeq_catalog_service.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/deck_screen.dart';
import 'package:skift_app/features/player/widgets/fx_console_sheet.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AutoEqCatalogService offline database & DSP math', () {
    test(
      'loads 6,000+ headphones & IEMs offline from bundled gzip asset and searches accurately',
      () async {
        final service = AutoEqCatalogService();
        final catalog = await service.loadCatalog();

        expect(catalog.length, greaterThanOrEqualTo(6000));
        expect(service.loadedCatalogCount, catalog.length);

        final popular = await service.searchCatalog('', limit: 25);
        expect(popular.totalCatalogCount, catalog.length);
        expect(popular.items, isNotEmpty);

        for (final query in <String>[
          'AirPods Pro',
          'WH-1000XM5',
          'Sennheiser HD 650',
          'Moondrop',
          'JBL',
        ]) {
          final res = await service.searchCatalog(query, limit: 15);
          expect(
            res.items,
            isNotEmpty,
            reason: 'Expected offline matches for "$query"',
          );
        }

        // Verify an offline profile resolves cleanly in offlineMode: true
        final xm5 = await service.searchCatalog('Sony WH-1000XM5', limit: 5);
        expect(xm5.items, isNotEmpty);
        final resolved = await service.resolveProfile(
          xm5.items.first,
          offlineMode: true,
        );
        expect(resolved.ok, isTrue, reason: resolved.error);
        expect(resolved.fromOfflineCache, isTrue);
        expect(resolved.entry!.bands.length, 10);
      },
    );

    test(
      'parses ParametricEQ.txt and evaluates RBJ biquads onto 10 ISO bands within DSP bounds',
      () {
        const sample = '''
Preamp: -4.2 dB
Filter 1: ON LSC Fc 105 Hz Gain 4.5 dB Q 0.70
Filter 2: ON PK Fc 1000 Hz Gain -2.5 dB Q 1.41
Filter 3: ON HSC Fc 8000 Hz Gain -3.5 dB Q 0.70
''';

        final entry = AutoEqCatalogService.buildEntryFromRawParametric(
          sample,
          name: 'Test IEM',
        );
        expect(entry, isNotNull);
        expect(entry!.model, 'Test IEM');
        expect(entry.preamp, closeTo(-4.2, 0.01));
        expect(entry.filters.length, 3);
        expect(entry.bands.length, 10);

        for (final g in entry.bands) {
          expect(g, inInclusiveRange(-12.0, 12.0));
          expect(g.isFinite, isTrue);
        }
        // Low-shelf boost at 32 Hz must be higher than mid cut at 1 kHz & high-shelf cut at 16 kHz
        expect(entry.bands[0], greaterThan(entry.bands[5]));
        expect(entry.bands[0], greaterThan(entry.bands[9]));

        expect(
          AutoEqCatalogService.buildEntryFromRawParametric('not valid eq'),
          isNull,
        );
      },
    );

    test(
      'returns embedded offline curve immediately and surfaces clear error for uncached synthetic item in offline mode',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('autoeq_test_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        const embeddedItem = AutoEqCatalogItem(
          name: 'Custom Offline IEM',
          source: 'crinacle',
          target: 'in-ear',
          by: 'crinacle',
          path: 'results/crinacle/in-ear/Custom Offline IEM',
          model: 'Custom Offline IEM',
          preamp: -3.1,
          bands: <double>[1.2, 0.8, -0.5, -1.0, 0.2, 0.5, 1.4, -0.8, -1.2, 0.6],
        );
        const uncachedItem = AutoEqCatalogItem(
          name: 'Unlisted Prototype Headphones 9999',
          source: 'oratory1990',
          target: 'over-ear',
          by: 'oratory1990',
          path: 'results/oratory1990/over-ear/Unlisted Prototype Headphones 9999',
          model: 'Unlisted Prototype Headphones 9999',
        );

        final service = AutoEqCatalogService(
          indexLoader: () async => const <AutoEqCatalogItem>[
            embeddedItem,
            uncachedItem,
          ],
          storageDirProvider: () async => tempDir,
        );
        await service.loadCatalog();

        expect(service.isCachedOffline(embeddedItem), isTrue);
        final okRes = await service.resolveProfile(
          embeddedItem,
          offlineMode: true,
        );
        expect(okRes.ok, isTrue);
        expect(okRes.fromOfflineCache, isTrue);
        expect(okRes.entry!.preamp, closeTo(-3.1, 0.01));
        expect(okRes.entry!.bands, embeddedItem.bands);

        expect(service.isCachedOffline(uncachedItem), isFalse);
        final errRes = await service.resolveProfile(
          uncachedItem,
          offlineMode: true,
        );
        expect(errRes.ok, isFalse);
        expect(errRes.error, contains('Offline Mode'));
      },
    );
  });

  group('FxConsolePanel AutoEQ Calibration UI', () {
    testWidgets(
      'searches offline catalog, applies profile, resets to Flat, and imports custom ParametricEQ.txt without overflow on 360x640',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(16),
                  child: FxConsolePanel(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final panelList = find.byKey(const Key('fx_console_panel_list'));
        final searchField = find.byKey(const Key('autoeq_search_field'));
        await tester.dragUntilVisible(
          searchField,
          panelList,
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();

        expect(find.text('AUTOEQ CALIBRATION'), findsOneWidget);
        expect(searchField, findsOneWidget);

        // Search offline for Sony WH-1000XM5
        await tester.enterText(searchField, 'Sony WH-1000XM5');
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        final applyBtn = find.byKey(const Key('autoeq_apply_0'));
        await tester.dragUntilVisible(
          applyBtn,
          panelList,
          const Offset(0, -140),
        );
        await tester.pumpAndSettle();
        expect(applyBtn, findsOneWidget);

        // Force offline mode so this test proves 100% offline apply with zero network
        container.read(appSettingsProvider.notifier).setOfflineMode(true);
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();

        final selected = container.read(audioFxProvider).selectedAutoEq;
        expect(selected, isNotNull);
        expect(selected!.model.toLowerCase(), contains('wh-1000xm5'));
        expect(find.byKey(const Key('autoeq_active_profile_card')), findsOneWidget);

        // Reset to Flat
        final flatBtn = find.byKey(const Key('autoeq_reset_flat_button'));
        await tester.dragUntilVisible(
          flatBtn,
          panelList,
          const Offset(0, 140),
        );
        await tester.pumpAndSettle();
        await tester.tap(flatBtn);
        await tester.pumpAndSettle();
        expect(container.read(audioFxProvider).selectedAutoEq, isNull);

        // Expand offline ParametricEQ.txt paste importer & apply custom curve
        final pasteToggle = find.byKey(const Key('autoeq_paste_toggle'));
        await tester.dragUntilVisible(
          pasteToggle,
          panelList,
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();
        await tester.tap(pasteToggle);
        await tester.pumpAndSettle();

        final rawInput = find.byKey(const Key('autoeq_raw_input'));
        await tester.dragUntilVisible(
          rawInput,
          panelList,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          rawInput,
          'Preamp: -3.5 dB\nFilter 1: ON LSC Fc 105 Hz Gain 2.8 dB Q 0.70\nFilter 2: ON PK Fc 3000 Hz Gain -2.2 dB Q 1.50',
        );
        await tester.pumpAndSettle();

        final applyRawBtn = find.byKey(const Key('autoeq_apply_raw_button'));
        await tester.dragUntilVisible(
          applyRawBtn,
          panelList,
          const Offset(0, -140),
        );
        await tester.pumpAndSettle();
        await tester.tap(applyRawBtn);
        await tester.pumpAndSettle();

        final custom = container.read(audioFxProvider).selectedAutoEq;
        expect(custom, isNotNull);
        expect(custom!.filters.length, 2);
        expect(custom.preamp, closeTo(-3.5, 0.01));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Sound Lab Headphone AutoEQ integrates AutoEqCalibrationCard offline search & apply',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 3.0;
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

        final tile = find.text('Headphone AutoEQ');
        await tester.scrollUntilVisible(tile, 220);
        await tester.tap(tile);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('fx_module_autoeq')), findsOneWidget);
        expect(find.byKey(const Key('sound_lab_autoeq_card')), findsOneWidget);

        final searchField = find.byKey(const Key('autoeq_search_field'));
        expect(searchField, findsOneWidget);
        await tester.enterText(searchField, 'Sony WH-1000XM5');
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        container.read(appSettingsProvider.notifier).setOfflineMode(true);
        final applyBtn = find.byKey(const Key('autoeq_apply_0'));
        await tester.ensureVisible(applyBtn);
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();

        final selected = container.read(audioFxProvider).selectedAutoEq;
        expect(selected, isNotNull);
        expect(selected!.model.toLowerCase(), contains('wh-1000xm5'));
        expect(find.byKey(const Key('autoeq_active_profile_card')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
