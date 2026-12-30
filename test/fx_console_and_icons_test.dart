import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/fx_console_sheet.dart';
import 'package:skift_app/features/pulse/widgets/effects_tab_bar.dart';
import 'package:skift_app/shared/widgets/inline_svg_icons.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every VibeMacro sound effect SVG is registered inline and exists on disk', () {
    for (final macro in VibeMacro.values) {
      expect(
        kInlineSvgIcons.containsKey(macro.svgAsset),
        isTrue,
        reason: 'Missing inline SVG entry for ${macro.svgAsset}',
      );
      expect(kInlineSvgIcons[macro.svgAsset], contains('<svg'));
      expect(
        File(macro.svgAsset).existsSync(),
        isTrue,
        reason: 'Missing SVG asset file on disk: ${macro.svgAsset}',
      );
    }
  });

  testWidgets('EffectsTabBar renders inline SVG icons for sound effects', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const Scaffold(body: EffectsTabBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fx_svg_original')), findsOneWidget);
    expect(find.byType(SvgPicture), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('upgraded FxConsolePanel renders active FX SVG icon, all 10 preset cards, and zero overflow on 360x640', (tester) async {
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

    expect(find.byKey(const Key('fx_console_hero_card')), findsNothing);
    expect(find.byKey(const Key('fx_console_presets_grid')), findsOneWidget);
    expect(find.text('STUDIO PATCH MACROS'), findsOneWidget);
    expect(find.text('STREAM QUALITY'), findsOneWidget);
    expect(find.text('AUTOEQ CALIBRATION'), findsOneWidget);
    expect(find.byKey(const Key('fx_console_autoeq_card')), findsOneWidget);

    for (final macro in VibeMacro.values) {
      final cardFinder = find.byKey(Key('fx_console_preset_${macro.id}'));
      await tester.dragUntilVisible(
        cardFinder,
        find.byKey(const Key('fx_console_panel_list')),
        const Offset(0, -140),
      );
      await tester.pumpAndSettle();
      expect(cardFinder, findsOneWidget);
      expect(find.byKey(Key('fx_console_svg_${macro.id}')), findsOneWidget);
    }

    // Tap Underwater preset and verify active macro updates cleanly
    await tester.tap(find.byKey(const Key('fx_console_preset_underwater')));
    await tester.pumpAndSettle();
    expect(container.read(audioFxProvider).activeMacro, VibeMacro.underwater);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'FxConsolePanel preserves EQ across sound presets and auto-switches to Custom at bottom when tweaking EQ in Nightcore',
    (tester) async {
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

      final fxCtrl = container.read(audioFxProvider.notifier);

      // 1. Select Nightcore, then pick Skift Signature EQ & tweak EQ -> Nightcore stays active (not flipped to Custom)
      fxCtrl.selectMacro(VibeMacro.nightcore);
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).activeMacro, VibeMacro.nightcore);
      expect(container.read(audioFxProvider).customMode, isFalse);

      final sigCard = find.byKey(const Key('fx_console_eq_preset_signature'));
      await tester.dragUntilVisible(
        sigCard,
        find.byKey(const Key('fx_console_panel_list')),
        const Offset(0, -140),
      );
      await tester.pumpAndSettle();
      await tester.tap(sigCard);
      await tester.pumpAndSettle();

      var afterEq = container.read(audioFxProvider);
      expect(afterEq.customMode, isFalse);
      expect(afterEq.activeMacro, VibeMacro.nightcore);
      expect(afterEq.speed, closeTo(VibeMacro.nightcore.speed, 0.001));
      expect(afterEq.pitch, closeTo(VibeMacro.nightcore.pitch, 0.001));
      expect(afterEq.eqPreset, EqPreset.signature);
      expect(afterEq.bassGainDb, closeTo(3.1, 0.01));

      fxCtrl.setEqBand(1, 6.0);
      await tester.pumpAndSettle();
      afterEq = container.read(audioFxProvider);
      expect(afterEq.customMode, isFalse);
      expect(afterEq.activeMacro, VibeMacro.nightcore);
      expect(afterEq.eqEnabled, isTrue);
      expect(afterEq.eqBands[1], closeTo(6.0, 0.001));

      // 2. Tweaking creative FX switches Sound Effects to Custom while keeping EQ intact
      fxCtrl.setReverbWet(0.45);
      await tester.pumpAndSettle();
      final afterCustomFx = container.read(audioFxProvider);
      expect(afterCustomFx.customMode, isTrue);
      expect(afterCustomFx.activeMacro, VibeMacro.nightcore);
      expect(afterCustomFx.eqBands[1], closeTo(6.0, 0.001));

      final customCard = find.byKey(const Key('fx_console_preset_custom'));
      await tester.dragUntilVisible(
        customCard,
        find.byKey(const Key('fx_console_panel_list')),
        const Offset(0, 140),
      );
      await tester.pumpAndSettle();
      expect(customCard, findsOneWidget);
      expect(find.text('NIGHTCORE + EQ'), findsOneWidget);

      // 3. Switching to another sound preset preserves the user's EQ & Tone
      fxCtrl.selectMacro(VibeMacro.slowedReverb);
      await tester.pumpAndSettle();
      final afterPreset = container.read(audioFxProvider);
      expect(afterPreset.activeMacro, VibeMacro.slowedReverb);
      expect(afterPreset.customMode, isFalse);
      expect(afterPreset.eqEnabled, isTrue);
      expect(afterPreset.eqBands[1], closeTo(6.0, 0.001));
      expect(afterPreset.bassGainDb, closeTo(3.1, 0.01));

      // 4. Tapping Custom restores custom creative FX while keeping current EQ
      await tester.tap(customCard);
      await tester.pumpAndSettle();
      final restored = container.read(audioFxProvider);
      expect(restored.customMode, isTrue);
      expect(restored.activeMacro, VibeMacro.nightcore);
      expect(restored.speed, closeTo(VibeMacro.nightcore.speed, 0.001));
      expect(restored.eqBands[1], closeTo(6.0, 0.001));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'FxConsoleFloatingModal matches PlayerAppearancePanel shell with centered header, Done footer, reset button, and zero overflow on 360x640',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      var closed = false;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Center(
                child: FxConsoleFloatingModal(
                  key: const Key('now_playing_fx_modal'),
                  onClose: () => closed = true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('now_playing_fx_modal')), findsOneWidget);
      expect(find.text('Sound Presets & FX'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.byKey(const Key('fx_console_header_reset_button')), findsNothing);

      // Select a preset -> header reset button appears and resets cleanly
      await tester.tap(find.byKey(const Key('fx_console_preset_nightcore')));
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).activeMacro, VibeMacro.nightcore);
      expect(find.byKey(const Key('fx_console_header_reset_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('fx_console_header_reset_button')));
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).activeMacro, VibeMacro.original);

      // Tap Done footer bar -> invokes onClose
      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
