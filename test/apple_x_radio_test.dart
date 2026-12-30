import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/radio_station.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/tuner/tuner_screen.dart';
import 'package:skift_app/features/tuner/widgets/apple_x_radio_view.dart';

final _fm = RadioStation(
  uuid: 'fm',
  name: 'Metro FM 98.7',
  streamUrl: 'https://example.com/fm',
  city: 'Manila',
  country: 'Philippines',
  codec: 'AAC',
  bitrate: 128,
  tags: const ['pop', 'hits'],
);
final _jazz = RadioStation(
  uuid: 'jazz',
  name: 'The Jazz Room',
  streamUrl: 'https://example.com/jazz',
  city: 'Cebu',
  country: 'Philippines',
  codec: 'MP3',
  bitrate: 192,
  tags: const ['jazz', 'soul'],
);

Future<List<String>> _showRadio(
  WidgetTester tester, {
  Size size = const Size(393, 852),
  bool dark = true,
  double scale = 1,
  bool active = false,
  bool buffering = false,
  bool offline = false,
  int tab = 0,
  AsyncValue<List<RadioStation>>? directory,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final search = TextEditingController();
  addTearDown(search.dispose);
  final events = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: dark
            ? SkiftTheme.dark(uiStyle: AppUiStyle.appleX)
            : SkiftTheme.light(uiStyle: AppUiStyle.appleX),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
                size: size, textScaler: TextScaler.linear(scale)),
            child: AppleXRadioView(
              offlineMode: offline,
              stationsAsync: directory ?? AsyncData([_fm, _jazz]),
              countries: RadioCountryEntry.curated,
              selectedCountry: 'PH',
              countryName: 'The Philippines',
              selectedCategory: 'top',
              searchController: search,
              searchQuery: '',
              vault: RadioVaultState(saved: [_jazz]),
              activeStation: active ? _fm : null,
              activeStationKey: active ? _fm.stableKey : null,
              isRadioPlaying: active && !buffering,
              isBuffering: buffering,
              sleepTimerActive: false,
              sleepTimerLabel: '',
              selectedTabIndex: tab,
              onSelectTabIndex: (i) => events.add('tab $i'),
              onSearchChanged: events.add,
              onClearSearch: search.clear,
              onSelectCategory: events.add,
              onOpenCountryPicker: () => events.add('country'),
              onTuneStation: (station, queue) =>
                  events.add('tune ${station.uuid} ${queue.length}'),
              onTogglePlayPause: () => events.add('pause'),
              onToggleSave: (station) => events.add('save ${station.uuid}'),
              onRandomStation: () => events.add('random'),
              onAddCustom: () => events.add('custom'),
              onOpenSleepTimer: () => events.add('timer'),
              onRetryDirectory: () => events.add('retry'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return events;
}

void main() {
  testWidgets('Saved search stays local and clears on returning to Discover',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'apple_x',
      'skift_radio_saved_stations_v1': jsonEncode([_fm, _jazz]),
    });
    final scope = ProviderContainer(overrides: [
      radioStationsProvider.overrideWith((ref) async => [_fm]),
      radioCountriesProvider
          .overrideWith((ref) async => RadioCountryEntry.curated),
    ]);
    addTearDown(scope.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: scope,
      child: MaterialApp(
        theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
        home: const Scaffold(body: TunerScreen()),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text(_fm.name), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'soul');
    await tester.pump(const Duration(milliseconds: 500));
    expect(scope.read(radioSearchQueryProvider), isEmpty);
    expect(find.text('Saved Stations'), findsOneWidget);
    expect(find.text(_fm.name), findsNothing);
    expect(find.text(_jazz.name), findsOneWidget);
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('apple_x_radio_play_fm')), findsOneWidget);
    expect(find.text('soul'), findsNothing);
  });

  testWidgets(
      'Radio can save without tuning, swipe stations and select a genre',
      (tester) async {
    final events = await _showRadio(tester);
    await tester.tap(find.byKey(const Key('apple_x_radio_country_pill')));
    await tester.tap(find.byKey(const Key('apple_x_radio_save_fm')));
    await tester.tap(find.byKey(const Key('apple_x_radio_play_fm')));
    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apple_x_radio_play_jazz')));
    await tester.tap(find.byKey(const Key('apple_x_radio_tile_jazz')));
    await tester.tap(find.text('See All'));
    await tester.pumpAndSettle();
    final extra = find.byKey(const Key('apple_x_radio_tile_indie'));
    await tester.ensureVisible(extra);
    await tester.tap(extra);
    expect(events,
        ['country', 'save fm', 'tune fm 2', 'tune jazz 2', 'jazz', 'indie']);
  });

  testWidgets('Active station toggles playback and Saved opens from the top',
      (tester) async {
    final events = await _showRadio(tester, active: true);
    await tester.tap(find.byKey(const Key('apple_x_radio_play_fm')));
    await tester.tap(find.text('Saved'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(events, ['pause', 'tab 1']);
  });

  testWidgets('Compact Radio handles large text and buffering in light mode',
      (tester) async {
    final events = await _showRadio(tester,
        dark: false,
        size: const Size(320, 568),
        scale: 1.6,
        active: true,
        buffering: true);
    expect(find.text('CONNECTING'), findsOneWidget);
    await tester.tap(find.byKey(const Key('apple_x_radio_play_fm')));
    expect(events, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Saved stations stay visible offline without a live carousel',
      (tester) async {
    final events = await _showRadio(tester, tab: 1, offline: true);
    expect(find.byType(PageView), findsNothing);
    expect(find.text('Radio is offline'), findsOneWidget);
    await tester.tap(find.text(_jazz.name));
    await tester.tap(find.byTooltip('Remove from Saved'));
    expect(events, ['save jazz']);
  });

  testWidgets('Directory errors show a working retry action', (tester) async {
    final events = await _showRadio(tester,
        directory: AsyncError(Exception('offline'), StackTrace.empty));
    expect(find.byType(PageView), findsNothing);
    await tester.tap(find.text('Try Again'));
    expect(events, ['retry']);
  });
}
