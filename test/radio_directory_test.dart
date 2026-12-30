import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/models/radio_station.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/tuner/tuner_screen.dart';
import 'package:skift_app/features/tuner/widgets/radio_player.dart';
import 'package:skift_app/features/tuner/widgets/radio_station_row.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final stations = List.generate(
    48,
    (index) => RadioStation(
      uuid: 's$index',
      name: 'Station $index',
      streamUrl: 'https://example.org/radio/$index',
      country: 'Philippines',
      codec: 'AAC',
      bitrate: 128,
    ),
  );

  Future<ProviderContainer> openRadio(
    WidgetTester tester, {
    double width = 393,
  }) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 852);
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        radioStationsProvider.overrideWith((ref) async {
          final query = ref.watch(radioSearchQueryProvider);
          return stations.where((s) => s.name.contains(query)).toList();
        }),
        radioCountriesProvider
            .overrideWith((ref) async => RadioCountryEntry.curated),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: width > 600 ? SkiftTheme.light() : SkiftTheme.dark(),
          home: const Scaffold(body: TunerScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  for (final width in [320.0, 780.0]) {
    testWidgets(
        'Discover shows playable stations before the map at width $width',
        (tester) async {
      await openRadio(tester, width: width);
      expect(tester.takeException(), isNull);
      expect(find.byType(RadioPlayer), findsOneWidget);
      expect(find.byType(RadioStationRow).hitTestable(), findsWidgets);
      expect(
        find.byType(RadioStationRow).evaluate().length,
        lessThan(stations.length),
      );
      await tester.tap(find.byTooltip('Sleep timer'));
      await tester.pumpAndSettle();
      expect(find.text('30m'), findsOneWidget);
    });
  }

  testWidgets(
      'Leaving Discover cancels pending search and keeps the chosen tab',
      (tester) async {
    final container = await openRadio(tester);
    await tester.enterText(
      find.byKey(const Key('radio_search_input')),
      'Station 3',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('radio_view_saved')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('No saved stations yet'), findsOneWidget);
    expect(container.read(radioSearchQueryProvider), isEmpty);
  });

  testWidgets('Player follows a change of station from the playback queue',
      (tester) async {
    final container = await openRadio(tester);
    container.read(radioVaultProvider.notifier).setActiveStation(stations[0]);
    final controller = container.read(audioControllerProvider.notifier);
    controller.state = container.read(audioControllerProvider).copyWith(
          currentTrack: stations[2].toMediaTrack(),
          isPlaying: true,
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final player = tester.widget<RadioPlayer>(find.byType(RadioPlayer));
    expect(player.station.stableKey, stations[2].stableKey);
    expect(player.isPlaying, isTrue);
    expect(find.text('ON AIR'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
  });

  testWidgets('Search prioritizes matches and clears back to the directory',
      (tester) async {
    await openRadio(tester);
    await tester.enterText(
      find.byKey(const Key('radio_search_input')),
      'Station 39',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(RadioPlayer), findsNothing);
    expect(find.byType(RadioStationRow), findsOneWidget);
    final match = tester.widget<RadioStationRow>(find.byType(RadioStationRow));
    expect(
      match.station.name,
      'Station 39',
    );
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.byType(RadioPlayer), findsOneWidget);
  });
}
