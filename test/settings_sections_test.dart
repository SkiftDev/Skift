import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/automix.dart';
import 'package:skift_app/core/audio/crossfade_replaygain.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/appearance_controls.dart';
import 'package:skift_app/shared/widgets/audio_settings_controls.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Dark audio and customization use the same graphite cards',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SkiftTheme.dark(),
        home: const AudioSettingsPage(
          pageKey: Key('settings'),
          title: 'Settings',
          closeLabel: 'Close',
          children: [
            AudioSection(
              'Playback',
              Icons.play_arrow,
              children: [
                AudioRow('Crossfade'),
                AudioRow('Gapless playback'),
              ],
            ),
            AppearanceGroup(children: [Text('Theme')]),
          ],
        ),
      ),
    );
    final page = tester.widget<Scaffold>(find.byKey(const Key('settings')));
    expect(page.backgroundColor, SkiftThemeTokens.darkSunsetPeach.canvas);
    for (final type in [AudioSection, AppearanceGroup]) {
      final card = tester.widget<Material>(
        find
            .descendant(of: find.byType(type), matching: find.byType(Material))
            .first,
      );
      expect(card.color, const Color(0xFF161618));
    }
  });

  Future<ProviderContainer> open(WidgetTester tester, String id) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = ProviderContainer();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: state,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => ProfileMenuSheet.showAppSettingsSheet(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final button = find.byKey(Key('settings_section_${id}_btn'));
    await tester.dragUntilVisible(
      button,
      find
          .descendant(
            of: find.byKey(const Key('app_settings_sheet')),
            matching: find.byType(ListView),
          )
          .first,
      const Offset(0, -140),
    );
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byKey(Key('settings_page_$id')), findsOneWidget);
    return state;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final target = find.byKey(Key(key));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'The settings gallery selects every layout and shows its controls',
      (tester) async {
    final state = await open(tester, 'player_appearance');
    for (final layout in MusicPlayerAppearance.values) {
      await tap(tester, 'player_appearance_option_${layout.id}');
      expect(state.read(appSettingsProvider).playerAppearance, layout);
      expect(
        find.byKey(Key('player_appearance_selected_border_${layout.id}')),
        findsOneWidget,
      );
    }
    await tap(tester, 'player_appearance_option_luma_aura');
    await tap(tester, 'luma_aura_shape_wave');
    expect(state.read(appSettingsProvider).lumaAuraShape, LumaAuraShape.wave);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Playback scale changes crossfade, ReplayGain and seeking',
      (tester) async {
    final state = await open(tester, 'playback');
    await tap(tester, 'settings_crossfade_6s');
    expect(state.read(appSettingsProvider).crossfadeSeconds, 6);
    await tap(tester, 'settings_automix_toggle');
    for (final style in AutomixStyle.values) {
      await tap(tester, 'settings_automix_${style.name}');
      expect(state.read(appSettingsProvider).automixStyle, style);
      expect(find.text(style.detail), findsOneWidget);
    }
    await tap(tester, 'settings_automix_toggle');
    expect(find.text('Mixing style'), findsNothing);
    expect(state.read(appSettingsProvider).crossfadeSeconds, 6);
    await tap(tester, 'settings_replaygain_track');
    expect(
      state.read(appSettingsProvider).replayGainMode,
      ReplayGainMode.track,
    );
    expect(
      find.byKey(const Key('settings_replaygain_clip_toggle')),
      findsOneWidget,
    );
    await tap(tester, 'settings_seek_step_15s');
    expect(state.read(appSettingsProvider).seekStepSeconds, 15);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Provider tabs swipe and validate an empty URL locally',
      (tester) async {
    await open(tester, 'provider_extensions');
    await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 800);
    await tester.pumpAndSettle();
    await tap(tester, 'ext_addon_add_button');
    expect(find.text('Paste an addon URL first.'), findsOneWidget);
    await tap(tester, 'ext_tab_builtin');
    await tap(tester, 'ext_more_menu_button');
    expect(find.byKey(const Key('ext_spatial_stream_card')), findsOneWidget);
    final surface = find.byType(BottomSheet);
    final bounds = tester.getRect(surface);
    expect(bounds.top, greaterThan(0));
    expect(bounds.bottom, 760);
    expect(bounds.width, 360);
    final sheet = tester.widget<BottomSheet>(surface);
    expect(sheet.backgroundColor, SkiftPalette.graphite);
    expect(sheet.showDragHandle, isFalse);
    await tester.tapAt(const Offset(12, 12));
    await tester.pumpAndSettle();
    expect(surface, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
