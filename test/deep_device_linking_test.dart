import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/credits/skift_credits_service.dart';
import 'package:skift_app/core/security/app_access_service.dart';
import 'package:skift_app/core/security/device_identity_service.dart';

class _MemoryStorage implements AppAccessStorage {
  final Map<String, String> values = <String, String>{};

  void clearAll() => values.clear();

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

class _FakeHardwareSource implements HardwareDeviceIdentitySource {
  _FakeHardwareSource(this.identity);

  HardwareDeviceIdentity? identity;

  @override
  Future<HardwareDeviceIdentity?> readHardwareIdentity() async => identity;
}

class _DeepLinkServerAdapter implements HttpClientAdapter {
  _DeepLinkServerAdapter({this.linkRpcNotFound = false});

  final bool linkRpcNotFound;
  final Map<String, String> anchorToCanonical = <String, String>{};
  final Map<String, int> deviceBalances = <String, int>{};
  final Map<String, Set<String>> redeemedCodesByDevice = <String, Set<String>>{};
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = options.data is Map
        ? Map<String, dynamic>.from(options.data as Map)
        : const <String, dynamic>{};

    if (options.path.endsWith('/rest/v1/rpc/link_device_identity')) {
      if (linkRpcNotFound) {
        return _json({'message': 'not found'}, status: 404);
      }
      final canonical = (body['p_canonical_device_uid'] ?? '').toString().trim();
      final legacy = (body['p_legacy_device_uid'] ?? '').toString().trim();
      final anchors = (body['p_anchors'] is List)
          ? (body['p_anchors'] as List).map((e) => e.toString()).toList()
          : const <String>[];

      var resolved = canonical;
      for (final a in anchors) {
        if (anchorToCanonical.containsKey(a)) {
          resolved = anchorToCanonical[a]!;
          break;
        }
      }
      for (final a in anchors) {
        anchorToCanonical.putIfAbsent(a, () => resolved);
      }

      var migrated = false;
      if (legacy.isNotEmpty && legacy != resolved) {
        final legacyBal = deviceBalances.remove(legacy) ?? 0;
        if (legacyBal > 0) {
          deviceBalances[resolved] = (deviceBalances[resolved] ?? 0) + legacyBal;
        }
        final legacyCodes = redeemedCodesByDevice.remove(legacy);
        if (legacyCodes != null && legacyCodes.isNotEmpty) {
          redeemedCodesByDevice
              .putIfAbsent(resolved, () => <String>{})
              .addAll(legacyCodes);
        }
        migrated = true;
      }

      return _json({
        'ok': true,
        'resolved_device_uid': resolved,
        'migrated_legacy': migrated,
      });
    }

    if (options.path.endsWith('/rest/v1/rpc/get_device_credits')) {
      final uid = (body['p_device_uid'] ?? '').toString().trim();
      final bal = deviceBalances[uid] ?? 0;
      return _json({
        'ok': true,
        'device_uid': uid,
        'balance': bal,
        'lifetime_earned': bal,
        'lifetime_spent': 0,
        'updated_at': DateTime.utc(2026, 12, 15).toIso8601String(),
        'transactions': const <Map<String, dynamic>>[],
      });
    }

    if (options.path.endsWith('/rest/v1/rpc/redeem_free_credit_code')) {
      final uid = (body['p_device_uid'] ?? '').toString().trim();
      final code = (body['p_code'] ?? '').toString().trim().toUpperCase();
      final used = redeemedCodesByDevice.putIfAbsent(uid, () => <String>{});
      if (used.contains(code)) {
        return _json({
          'ok': false,
          'code': 'device_limit_reached',
          'error': 'This device has already redeemed this code.',
        });
      }
      used.add(code);
      deviceBalances[uid] = (deviceBalances[uid] ?? 0) + 5;
      return _json({
        'ok': true,
        'code': code,
        'target': 'device',
        'credits_added': 5,
        'balance_after': deviceBalances[uid],
        'device_redemptions_used': 1,
        'device_redemptions_remaining': 0,
      });
    }

    return _json({'ok': false, 'error': 'unexpected path'}, status: 404);
  }

  ResponseBody _json(Map<String, dynamic> data, {int status = 200}) {
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }
}

void main() {
  const config = SkiftAppConfig(
    apiBaseUrl: '',
    supabaseUrl: 'https://example.supabase.co',
    supabasePublishableKey: 'sb_publishable_test_key',
  );

  const androidHwIdentity = HardwareDeviceIdentity(
    platform: 'android',
    canonicalDeviceUid: 'lrb_hw_0123456789abcdef0123456789abcdef',
    anchors: <String>[
      'wv:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      'aid:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
    ],
  );

  group('Deep Device Linking', () {
    test(
        'clearing app data preserves guest credits and blocks re-redeeming free credit codes',
        () async {
      final server = _DeepLinkServerAdapter();
      final dio = Dio()..httpClientAdapter = server;
      final storage = _MemoryStorage();
      final hw = _FakeHardwareSource(androidHwIdentity);

      // 1. First install (unlogged in): redeem FREE5 -> 5 credits
      final access1 = AppAccessService(
        config: config,
        dio: dio,
        storage: storage,
        hardwareIdentitySource: hw,
      );
      final creditsService = SkiftCreditsService(config: config, dio: dio);
      final uid1 = await access1.getOrCreateDeviceUid();
      expect(uid1, androidHwIdentity.canonicalDeviceUid);

      final firstRedeem = await creditsService.redeemFreeCreditCode(
        code: 'FREE5',
        deviceUid: uid1,
      );
      expect(firstRedeem.creditsAdded, 5);
      expect(firstRedeem.balanceAfter, 5);

      // 2. Simulate Android "Clear Storage / Clear Data" (wipes all local storage)
      storage.clearAll();

      // 3. Cold relaunch with fresh AppAccessService & CreditsController
      final access2 = AppAccessService(
        config: config,
        dio: dio,
        storage: storage,
        hardwareIdentitySource: hw,
      );
      final uid2 = await access2.getOrCreateDeviceUid();
      expect(uid2, uid1);

      final restored = await creditsService.fetchDeviceCredits(uid2);
      expect(restored.balance, 5);

      // 4. Attempting to abuse FREE5 again after clearing data is rejected
      await expectLater(
        creditsService.redeemFreeCreditCode(code: 'FREE5', deviceUid: uid2),
        throwsA(
          isA<FlacDownloadCreditException>().having(
            (e) => e.code,
            'code',
            'device_limit_reached',
          ),
        ),
      );
    });

    test('migrates legacy random device UID balance and redemptions to hardware UID',
        () async {
      final server = _DeepLinkServerAdapter();
      const legacyUid = 'lrb_11112222333344445555666677778888';
      server.deviceBalances[legacyUid] = 7;
      server.redeemedCodesByDevice[legacyUid] = <String>{'FREE5'};

      final dio = Dio()..httpClientAdapter = server;
      final storage = _MemoryStorage();
      storage.values[AppAccessService.storageDeviceUidKey] = legacyUid;

      final access = AppAccessService(
        config: config,
        dio: dio,
        storage: storage,
        hardwareIdentitySource: _FakeHardwareSource(androidHwIdentity),
      );

      final resolvedUid = await access.getOrCreateDeviceUid();
      expect(resolvedUid, androidHwIdentity.canonicalDeviceUid);
      expect(server.deviceBalances[resolvedUid], 7);
      expect(server.deviceBalances.containsKey(legacyUid), isFalse);
      expect(server.redeemedCodesByDevice[resolvedUid], contains('FREE5'));
    });

    test(
        'cross-anchor server linking catches spoofed ANDROID_ID when Widevine anchor matches',
        () async {
      final server = _DeepLinkServerAdapter();
      final dio = Dio()..httpClientAdapter = server;

      // Original device registers both Widevine + ANDROID_ID anchors
      final access1 = AppAccessService(
        config: config,
        dio: dio,
        storage: _MemoryStorage(),
        hardwareIdentitySource: _FakeHardwareSource(androidHwIdentity),
      );
      final originalUid = await access1.getOrCreateDeviceUid();
      expect(originalUid, androidHwIdentity.canonicalDeviceUid);

      // Abuser clears app data AND spoofs ANDROID_ID, producing a new composite UID
      // while Widevine DRM anchor stays identical
      const spoofedHw = HardwareDeviceIdentity(
        platform: 'android',
        canonicalDeviceUid: 'lrb_hw_99999999999999999999999999999999',
        anchors: <String>[
          'wv:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          'aid:cccccccccccccccccccccccccccccccc',
        ],
      );
      final access2 = AppAccessService(
        config: config,
        dio: dio,
        storage: _MemoryStorage(),
        hardwareIdentitySource: _FakeHardwareSource(spoofedHw),
      );

      final resolvedAfterSpoof = await access2.getOrCreateDeviceUid();
      expect(resolvedAfterSpoof, originalUid);
    });

    test('gracefully uses hardware UID even if link_device_identity RPC returns 404',
        () async {
      final server = _DeepLinkServerAdapter(linkRpcNotFound: true);
      final dio = Dio()..httpClientAdapter = server;
      final storage = _MemoryStorage();

      final access = AppAccessService(
        config: config,
        dio: dio,
        storage: storage,
        hardwareIdentitySource: _FakeHardwareSource(androidHwIdentity),
      );

      final uid = await access.getOrCreateDeviceUid();
      expect(uid, androidHwIdentity.canonicalDeviceUid);
      expect(storage.values[AppAccessService.storageDeviceUidKey], uid);
    });

    test('Windows MachineGuid derivation is deterministic and formatted properly',
        () {
      final uid1 = MethodChannelHardwareDeviceIdentitySource
          .deriveWindowsDeviceUid('A1B2C3D4-E5F6-7890-ABCD-EF1234567890');
      final uid2 = MethodChannelHardwareDeviceIdentitySource
          .deriveWindowsDeviceUid(' a1b2c3d4-e5f6-7890-abcd-ef1234567890 ');
      expect(uid1, uid2);
      expect(uid1, startsWith('lrb_win_'));
      expect(uid1.length, 40);

      final anchor = MethodChannelHardwareDeviceIdentitySource
          .deriveWindowsAnchor('a1b2c3d4-e5f6-7890-abcd-ef1234567890');
      expect(anchor, startsWith('win:'));
      expect(anchor.length, 36);
    });
  });
}
