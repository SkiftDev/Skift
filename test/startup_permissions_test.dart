import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/permissions/app_startup_permissions_service.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'Android 13+ first launch requests notification then audio (skips legacy storage) and runs only once',
    () async {
      final requested = <Permission>[];
      final service = AppStartupPermissionsService(
        platformOverride: StartupPermissionPlatform.android,
        getStatus: (_) async => PermissionStatus.denied,
        requestPermission: (p) async {
          requested.add(p);
          return PermissionStatus.granted;
        },
      );

      final first = await service.requestOnFirstLaunch();
      expect(first.prompted, isTrue);
      expect(first.notificationGranted, isTrue);
      expect(first.storageGranted, isTrue);
      expect(
        requested,
        equals(<Permission>[Permission.notification, Permission.audio]),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kInitialPermissionsPromptedKey), isTrue);

      // Second launch must not re-prompt
      requested.clear();
      final second = await service.requestOnFirstLaunch();
      expect(second.prompted, isFalse);
      expect(requested, isEmpty);
    },
  );

  test(
    'Android <=12 first launch falls back to legacy storage permission when READ_MEDIA_AUDIO is unavailable',
    () async {
      final requested = <Permission>[];
      final service = AppStartupPermissionsService(
        platformOverride: StartupPermissionPlatform.android,
        getStatus: (_) async => PermissionStatus.denied,
        requestPermission: (p) async {
          requested.add(p);
          if (p == Permission.audio) return PermissionStatus.denied;
          return PermissionStatus.granted;
        },
      );

      final result = await service.requestOnFirstLaunch();
      expect(result.prompted, isTrue);
      expect(result.notificationGranted, isTrue);
      expect(result.storageGranted, isTrue);
      expect(
        requested,
        equals(<Permission>[
          Permission.notification,
          Permission.audio,
          Permission.storage,
        ]),
      );
    },
  );

  test('iOS first launch requests notifications only', () async {
    final requested = <Permission>[];
    final service = AppStartupPermissionsService(
      platformOverride: StartupPermissionPlatform.ios,
      getStatus: (_) async => PermissionStatus.denied,
      requestPermission: (p) async {
        requested.add(p);
        return PermissionStatus.granted;
      },
    );

    final result = await service.requestOnFirstLaunch();
    expect(result.prompted, isTrue);
    expect(result.notificationGranted, isTrue);
    expect(requested, equals(<Permission>[Permission.notification]));
  });

  test('Desktop/Web skips mobile runtime permission prompts', () async {
    var calls = 0;
    final service = AppStartupPermissionsService(
      platformOverride: StartupPermissionPlatform.other,
      getStatus: (_) async {
        calls++;
        return PermissionStatus.denied;
      },
      requestPermission: (_) async {
        calls++;
        return PermissionStatus.denied;
      },
    );

    final result = await service.requestOnFirstLaunch();
    expect(result.prompted, isFalse);
    expect(calls, 0);
  });

  testWidgets(
    'SkiftApp automatically requests startup permissions on first open after first frame',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final requested = <Permission>[];
      final fakeService = AppStartupPermissionsService(
        platformOverride: StartupPermissionPlatform.android,
        getStatus: (_) async => PermissionStatus.denied,
        requestPermission: (p) async {
          requested.add(p);
          return PermissionStatus.granted;
        },
      );

      final container = ProviderContainer(
        overrides: [
          startupPermissionsServiceProvider.overrideWithValue(fakeService),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: false),
          ),
          pulseFeedProvider.overrideWith(
            (ref) async => const PulseFeedData.offline(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SkiftApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        requested,
        equals(<Permission>[Permission.notification, Permission.audio]),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
