import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/security/app_access_controller.dart';
import 'package:skift_app/core/security/app_access_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryAccessStorage implements AppAccessStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

class _FakeAccessAdapter implements HttpClientAdapter {
  _FakeAccessAdapter(this.handler);

  ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }
}

ResponseBody _jsonResponse(Map<String, dynamic> body, {int status = 200}) {
  return ResponseBody.fromString(
    _encode(body),
    status,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
    },
  );
}

String _encode(Map<String, dynamic> map) {
  final entries = map.entries.map((e) {
    final k = '"${e.key}"';
    final v = e.value;
    if (v == null) return '$k:null';
    if (v is bool || v is num) return '$k:$v';
    final escaped = v.toString().replaceAll('\\', '\\\\').replaceAll('"', '\\"');
    return '$k:"$escaped"';
  }).join(',');
  return '{$entries}';
}

void main() {
  const testConfig = SkiftAppConfig(
    apiBaseUrl: '',
    supabaseUrl: 'https://example.supabase.co',
    supabasePublishableKey: 'sb_publishable_test_key',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppAccessService (local/guest mode + 24h lease + sticky lock)', () {
    test('allows guest/local mode via anon apikey without Authorization header',
        () async {
      final storage = _MemoryAccessStorage();
      final now = DateTime.utc(2026, 12, 13, 12, 0);
      final adapter = _FakeAccessAdapter(
        (req) => _jsonResponse(<String, dynamic>{
          'ok': true,
          'allowed': true,
          'reason': 'ok',
          'min_build_number': 1,
          'lease_hours': 24,
          'server_time': now.toIso8601String(),
        }),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AppAccessService(
        config: testConfig,
        dio: dio,
        storage: storage,
        nowUtc: () => now,
        buildNumber: 1,
        platformName: 'android',
      );

      final result = await service.verifyAccess(session: null);

      expect(result.isAllowed, isTrue);
      expect(result.reason, AppAccessReason.ok);
      expect(result.deviceUid, startsWith('lrb_'));
      expect(adapter.requests.length, 1);
      expect(adapter.requests.first.headers['apikey'], 'sb_publishable_test_key');
      expect(adapter.requests.first.headers.containsKey('Authorization'), isFalse);
    });

    test('offline within 24h lease stays allowed, then locks after 24h',
        () async {
      final storage = _MemoryAccessStorage();
      var now = DateTime.utc(2026, 12, 13, 12, 0);
      var online = true;
      final adapter = _FakeAccessAdapter((req) {
        if (!online) {
          throw DioException.connectionError(
            requestOptions: req,
            reason: 'offline',
          );
        }
        return _jsonResponse(<String, dynamic>{
          'ok': true,
          'allowed': true,
          'reason': 'ok',
          'min_build_number': 1,
          'lease_hours': 24,
          'server_time': now.toIso8601String(),
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AppAccessService(
        config: testConfig,
        dio: dio,
        storage: storage,
        nowUtc: () => now,
        buildNumber: 1,
        platformName: 'android',
      );

      // Initial online verification seeds 24h lease
      expect((await service.verifyAccess()).isAllowed, isTrue);

      // Go offline 12 hours later -> still valid
      online = false;
      now = now.add(const Duration(hours: 12));
      final withinLease = await service.verifyAccess();
      expect(withinLease.isAllowed, isTrue);
      expect(withinLease.reason, AppAccessReason.offlineLeaseValid);

      // 25 hours offline -> lease expired, must reconnect
      now = now.add(const Duration(hours: 13));
      final expired = await service.verifyAccess();
      expect(expired.isBlocked, isTrue);
      expect(expired.reason, AppAccessReason.leaseExpired);
    });

    test('rolling device clock backwards invalidates offline lease', () async {
      final storage = _MemoryAccessStorage();
      var now = DateTime.utc(2026, 12, 13, 12, 0);
      var online = true;
      final adapter = _FakeAccessAdapter((req) {
        if (!online) {
          throw DioException.connectionError(
            requestOptions: req,
            reason: 'offline',
          );
        }
        return _jsonResponse(<String, dynamic>{
          'ok': true,
          'allowed': true,
          'reason': 'ok',
          'lease_hours': 24,
          'server_time': now.toIso8601String(),
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AppAccessService(
        config: testConfig,
        dio: dio,
        storage: storage,
        nowUtc: () => now,
      );

      expect((await service.verifyAccess()).isAllowed, isTrue);

      // Roll phone clock back 2 hours while offline
      online = false;
      now = now.subtract(const Duration(hours: 2));
      final tampered = await service.verifyAccess();
      expect(tampered.isBlocked, isTrue);
      expect(tampered.reason, AppAccessReason.clockTampered);
    });

    test('first launch offline fails closed (offlineUnverified)', () async {
      final storage = _MemoryAccessStorage();
      final adapter = _FakeAccessAdapter((req) {
        throw DioException.connectionError(
          requestOptions: req,
          reason: 'airplane mode',
        );
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AppAccessService(
        config: testConfig,
        dio: dio,
        storage: storage,
      );

      final result = await service.verifyAccess();
      expect(result.isBlocked, isTrue);
      expect(result.reason, AppAccessReason.offlineUnverified);
    });

    test('remote kill switch sets sticky lock that survives going offline',
        () async {
      final storage = _MemoryAccessStorage();
      var now = DateTime.utc(2026, 12, 13, 12, 0);
      var mode = 'enabled';
      final adapter = _FakeAccessAdapter((req) {
        if (mode == 'offline') {
          throw DioException.connectionError(
            requestOptions: req,
            reason: 'offline',
          );
        }
        if (mode == 'disabled') {
          return _jsonResponse(<String, dynamic>{
            'ok': true,
            'allowed': false,
            'reason': 'app_disabled',
            'title': 'Skift Beta is Closed',
            'message': 'Thanks for testing.',
            'server_time': now.toIso8601String(),
          });
        }
        return _jsonResponse(<String, dynamic>{
          'ok': true,
          'allowed': true,
          'reason': 'ok',
          'lease_hours': 24,
          'server_time': now.toIso8601String(),
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AppAccessService(
        config: testConfig,
        dio: dio,
        storage: storage,
        nowUtc: () => now,
      );

      // First verified allowed
      expect((await service.verifyAccess()).isAllowed, isTrue);

      // Admin flips kill switch -> locks immediately
      mode = 'disabled';
      final locked = await service.verifyAccess();
      expect(locked.isBlocked, isTrue);
      expect(locked.reason, AppAccessReason.appDisabled);
      expect(locked.title, 'Skift Beta is Closed');

      // User turns on Airplane Mode 1 minute later -> MUST stay locked!
      mode = 'offline';
      now = now.add(const Duration(minutes: 1));
      final offlineAfterLock = await service.verifyAccess();
      expect(offlineAfterLock.isBlocked, isTrue);
      expect(offlineAfterLock.reason, AppAccessReason.appDisabled);

      // Admin re-enables online -> unlocks
      mode = 'enabled';
      final unlocked = await service.verifyAccess();
      expect(unlocked.isAllowed, isTrue);
    });

    test('evaluateStartupAccess returns instant sticky lock without network wait',
        () async {
      final storage = _MemoryAccessStorage();
      var calls = 0;
      final adapter = _FakeAccessAdapter((req) {
        calls++;
        return _jsonResponse(<String, dynamic>{
          'ok': true,
          'allowed': false,
          'reason': 'app_disabled',
          'title': 'Closed',
          'message': 'Beta closed.',
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AppAccessService(
        config: testConfig,
        dio: dio,
        storage: storage,
      );

      // Seed sticky lock via live call
      expect((await service.verifyAccess()).isBlocked, isTrue);
      expect(calls, 1);

      // Restarting app returns blocked immediately from sticky lock (0 network calls)
      final restartState = await service.evaluateStartupAccess();
      expect(restartState.isBlocked, isTrue);
      expect(calls, 1);
    });
  });

  group('AppAccessController + SkiftApp lock screen UI', () {
    test('fires onAccessBlocked callback when remote policy locks access',
        () async {
      final storage = _MemoryAccessStorage();
      var blockedCalls = 0;
      final adapter = _FakeAccessAdapter(
        (_) => _jsonResponse(<String, dynamic>{
          'ok': true,
          'allowed': false,
          'reason': 'app_disabled',
          'title': 'Closed',
          'message': 'Paused.',
        }),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AppAccessService(
        config: testConfig,
        dio: dio,
        storage: storage,
      );

      final controller = AppAccessController(
        service: service,
        readSession: () => null,
        enabled: true,
        onAccessBlocked: () => blockedCalls++,
      );
      addTearDown(controller.dispose);

      await controller.refresh(forceNewRequest: true);
      expect(controller.state.isBlocked, isTrue);
      expect(blockedCalls, greaterThanOrEqualTo(1));
    });

    testWidgets('SkiftApp renders non-dismissible AppAccessLockedScreen when blocked',
        (tester) async {
      final storage = _MemoryAccessStorage();
      final adapter = _FakeAccessAdapter(
        (_) => _jsonResponse(<String, dynamic>{
          'ok': true,
          'allowed': false,
          'reason': 'app_disabled',
          'title': 'Skift Beta is Closed',
          'message': 'Public beta testing has ended.',
        }),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AppAccessService(
        config: testConfig,
        dio: dio,
        storage: storage,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appAccessGateEnabledProvider.overrideWithValue(true),
            appAccessServiceProvider.overrideWithValue(service),
            initialAppAccessStateProvider.overrideWithValue(
              const AppAccessState.blocked(
                reason: AppAccessReason.appDisabled,
                title: 'Skift Beta is Closed',
                message: 'Public beta testing has ended.',
                deviceUid: 'lrb_testdevice01',
              ),
            ),
            onboardingCompletedProvider.overrideWith(
              (_) => OnboardingNotifier(initialValue: true),
            ),
          ],
          child: const SkiftApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('app_access_locked_screen')), findsOneWidget);
      final heroBox = tester.widget<SizedBox>(
        find.byKey(const Key('access_gate_hero_svg')),
      );
      expect(heroBox.width, 149);
      expect(heroBox.height, 150);
      expect(find.text('BETA CLOSED'), findsNothing);
      expect(find.text('Skift Beta is Closed'), findsOneWidget);
      expect(find.text('Public beta testing has ended.'), findsOneWidget);
      expect(find.byKey(const Key('access_gate_retry_button')), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Re-check Access'), findsNothing);
      expect(find.byKey(const Key('access_gate_sign_in_button')), findsNothing);
      expect(find.text('Admin Sign In'), findsNothing);
    });
  });
}
