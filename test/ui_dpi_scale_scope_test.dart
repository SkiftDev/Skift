import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/core/theme/ui_dpi_scale_scope.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Font size preserves viewport, pixel density and device scaling',
      (tester) async {
    const base = MediaQueryData(
      size: Size(390, 844),
      devicePixelRatio: 3,
      textScaler: TextScaler.linear(1.25),
    );
    await tester.pumpWidget(
      const MediaQuery(
        data: base,
        child: UiDpiScaleScope(
          referenceLogicalWidth: null,
          textScale: 1.2,
          child: SizedBox(key: Key('sample')),
        ),
      ),
    );
    final context = tester.element(find.byKey(const Key('sample')));
    final actual = MediaQuery.of(context);
    expect(actual.size, base.size);
    expect(actual.devicePixelRatio, base.devicePixelRatio);
    expect(actual.textScaler.scale(16), closeTo(24, 0.001));
  });

  test('AppScreenSize presets default to 100% and persist via AppSettingsNotifier', () async {
    expect(AppScreenSize.fromId(null), AppScreenSize.normal100);
    expect(AppScreenSize.fromId('75'), AppScreenSize.compact75);
    expect(AppScreenSize.fromId('100'), AppScreenSize.normal100);
    expect(AppScreenSize.fromId('125'), AppScreenSize.large125);
    expect(AppScreenSize.compact75.scale, 0.90);
    expect(AppScreenSize.normal100.scale, 1.0);
    expect(AppScreenSize.large125.scale, greaterThan(1.0));

    final ctrl = AppSettingsNotifier();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(ctrl.state.screenSize, AppScreenSize.normal100);

    await ctrl.setScreenSize(AppScreenSize.compact75);
    expect(ctrl.state.screenSize, AppScreenSize.compact75);

    final hydrated = AppSettingsNotifier();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(hydrated.state.screenSize, AppScreenSize.compact75);

    await hydrated.setScreenSize(AppScreenSize.large125);
    expect(hydrated.state.screenSize, AppScreenSize.large125);

    ctrl.dispose();
    hydrated.dispose();
  });

  test('UiDpiScaleScope.scaleMediaQuery expands 75%, preserves 100%, enlarges 125%', () {
    const base = MediaQueryData(
      size: Size(390, 844),
      devicePixelRatio: 3.0,
      padding: EdgeInsets.only(top: 47, bottom: 34),
      viewPadding: EdgeInsets.only(top: 47, bottom: 34),
      viewInsets: EdgeInsets.only(bottom: 300),
      systemGestureInsets: EdgeInsets.only(left: 16, right: 16),
    );

    final compact = UiDpiScaleScope.scaleMediaQuery(
      base,
      AppScreenSize.compact75.scale,
    );
    expect(compact.size.width, greaterThan(base.size.width));
    expect(
      compact.size.width * compact.devicePixelRatio,
      closeTo(base.size.width * base.devicePixelRatio, 0.01),
    );
    expect(
      compact.padding.top * AppScreenSize.compact75.scale,
      closeTo(47, 0.01),
    );

    final normal = UiDpiScaleScope.scaleMediaQuery(
      base,
      AppScreenSize.normal100.scale,
    );
    expect(normal.size, base.size);
    expect(normal.devicePixelRatio, base.devicePixelRatio);

    final large = UiDpiScaleScope.scaleMediaQuery(
      base,
      AppScreenSize.large125.scale,
    );
    expect(large.size.width, lessThan(base.size.width));
    expect(
      large.size.width * large.devicePixelRatio,
      closeTo(base.size.width * base.devicePixelRatio, 0.01),
    );
    expect(
      large.viewInsets.bottom * AppScreenSize.large125.scale,
      closeTo(300, 0.01),
    );
  });

  test('UiDpiScaleScope.autoScaleForViewport normalizes phones to 432 dp without zooming tablets', () {
    // Reference phone (1080x2400 @ 400 dpi -> 432x960 dp): exact 1.0 pass-through.
    expect(
      UiDpiScaleScope.autoScaleForViewport(const Size(432, 960)),
      closeTo(1.0, 0.0001),
    );

    // Standard 390 dp and 412 dp phones scale down so logical width hits 432 dp.
    final scale390 = UiDpiScaleScope.autoScaleForViewport(const Size(390, 844));
    expect(390 / scale390, closeTo(kSkiftReferenceLogicalWidth, 0.01));

    final scale412 = UiDpiScaleScope.autoScaleForViewport(const Size(412, 915));
    expect(412 / scale412, closeTo(kSkiftReferenceLogicalWidth, 0.01));

    // Compact 360 dp phone scales down to 432 dp.
    final scale360 = UiDpiScaleScope.autoScaleForViewport(const Size(360, 800));
    expect(360 / scale360, closeTo(kSkiftReferenceLogicalWidth, 0.01));

    // Landscape uses shortestSide so rotating does not blow up the UI.
    expect(
      UiDpiScaleScope.autoScaleForViewport(const Size(844, 390)),
      closeTo(scale390, 0.0001),
    );

    // Very narrow screen clamps at floor for readability.
    expect(
      UiDpiScaleScope.autoScaleForViewport(const Size(300, 640)),
      closeTo(kSkiftMinAutoDpiScale, 0.0001),
    );

    // Larger screens / tablets never zoom above 1.0x.
    expect(
      UiDpiScaleScope.autoScaleForViewport(const Size(800, 1280)),
      closeTo(1.0, 0.0001),
    );
  });

  testWidgets('ScreenSizeSelector switches 75%, 100%, 125% on auto-normalized baseline and preserves corner hit-testing', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    Size? observedSize;
    var cornerTapped = false;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final screenSize = ref.watch(
              appSettingsProvider.select((s) => s.screenSize),
            );
            return MaterialApp(
              theme: SkiftTheme.dark(minimal: true),
              builder: (context, child) => UiDpiScaleScope(
                scale: screenSize.scale,
                child: child ?? const SizedBox.shrink(),
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    observedSize = MediaQuery.sizeOf(context);
                    return Stack(
                      children: [
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: ScreenSizeSelector(),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomRight,
                          child: SizedBox(
                            width: 64,
                            height: 64,
                            child: GestureDetector(
                              key: const Key('bottom_right_target'),
                              onTap: () => cornerTapped = true,
                              child: const ColoredBox(color: Colors.red),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default 100% auto-normalizes a 390 dp phone to the 432 dp signature width
    expect(observedSize!.width, closeTo(kSkiftReferenceLogicalWidth, 0.5));

    // Switch to 75% (wider relative to 432 dp baseline)
    await tester.tap(find.byKey(const Key('screen_size_option_75')));
    await tester.pumpAndSettle();
    expect(
      observedSize!.width,
      closeTo(kSkiftReferenceLogicalWidth / AppScreenSize.compact75.scale, 0.5),
    );

    // Switch to 125% (larger UI relative to 432 dp baseline)
    await tester.tap(find.byKey(const Key('screen_size_option_125')));
    await tester.pumpAndSettle();
    expect(
      observedSize!.width,
      closeTo(kSkiftReferenceLogicalWidth / AppScreenSize.large125.scale, 0.5),
    );

    // Corner hit-testing still works at 125%
    await tester.tap(find.byKey(const Key('bottom_right_target')));
    await tester.pump();
    expect(cornerTapped, isTrue);
  });
}
