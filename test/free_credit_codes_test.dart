import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/credits/skift_credits_service.dart';
import 'package:skift_app/core/downloads/music_download_controller.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockFreeCreditCodeConfig {
  _MockFreeCreditCodeConfig({
    required this.creditsAmount,
    required this.maxPerDevice,
    required this.maxTotalSlots,
  });

  final int creditsAmount;
  final int maxPerDevice;
  final int maxTotalSlots;
  int slotsUsed = 0;
  final Map<String, int> deviceUses = <String, int>{};
}

class _DeviceCreditsServerAdapter implements HttpClientAdapter {
  _DeviceCreditsServerAdapter({
    required this.codes,
    this.flacBytes,
    this.edgeFunctionReturns404 = false,
  });

  final Map<String, _MockFreeCreditCodeConfig> codes;
  final Map<String, int> deviceBalances = <String, int>{};
  final Uint8List? flacBytes;
  final bool edgeFunctionReturns404;
  final List<RequestOptions> requests = <RequestOptions>[];
  int finishedGrants = 0;
  int refundedGrants = 0;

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

    if (options.path.endsWith('/rest/v1/rpc/get_device_credits')) {
      final uid = (body['p_device_uid'] ?? '').toString().trim();
      final bal = deviceBalances[uid] ?? 0;
      return ResponseBody.fromString(
        jsonEncode({
          'ok': true,
          'device_uid': uid,
          'balance': bal,
          'lifetime_earned': bal,
          'lifetime_spent': 0,
          'updated_at': DateTime.utc(2026, 12, 14).toIso8601String(),
          'transactions': const <Map<String, dynamic>>[],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        },
      );
    }

    if (options.path.endsWith('/rest/v1/rpc/redeem_free_credit_code')) {
      final code = (body['p_code'] ?? '').toString().trim().toUpperCase();
      final uid = (body['p_device_uid'] ?? '').toString().trim();
      final cfg = codes[code];
      if (cfg == null) {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': false,
            'code': 'invalid_code',
            'error': 'Free credit code not found or no longer active.',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        );
      }
      if (cfg.slotsUsed >= cfg.maxTotalSlots) {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': false,
            'code': 'code_exhausted',
            'error': 'This code has reached its total redemption limit.',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        );
      }
      final usedByDevice = cfg.deviceUses[uid] ?? 0;
      if (usedByDevice >= cfg.maxPerDevice) {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': false,
            'code': 'device_limit_reached',
            'device_redemptions_used': usedByDevice,
            'max_redemptions_per_device': cfg.maxPerDevice,
            'error':
                'This device has reached the redemption limit (${cfg.maxPerDevice}x) for this code.',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        );
      }
      cfg.slotsUsed += 1;
      cfg.deviceUses[uid] = usedByDevice + 1;
      final newBal = (deviceBalances[uid] ?? 0) + cfg.creditsAmount;
      deviceBalances[uid] = newBal;

      return ResponseBody.fromString(
        jsonEncode({
          'ok': true,
          'code': code,
          'target': 'device',
          'credits_added': cfg.creditsAmount,
          'balance_after': newBal,
          'device_redemptions_used': cfg.deviceUses[uid],
          'device_redemptions_remaining':
              cfg.maxPerDevice - cfg.deviceUses[uid]!,
          'slots_remaining': cfg.maxTotalSlots - cfg.slotsUsed,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        },
      );
    }

    if (options.path.endsWith('/rest/v1/rpc/get_free_credit_code_status')) {
      final code = (body['p_code'] ?? '').toString().trim().toUpperCase();
      final uid = (body['p_device_uid'] ?? '').toString().trim();
      final cfg = codes[code];
      if (cfg == null) {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': false,
            'code': 'invalid_code',
            'error': 'Free credit code not found.',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        );
      }
      final usedByDevice = cfg.deviceUses[uid] ?? 0;
      final slotsLeft = (cfg.maxTotalSlots - cfg.slotsUsed).clamp(0, 1 << 30);
      return ResponseBody.fromString(
        jsonEncode({
          'ok': true,
          'code': code,
          'credits_amount': cfg.creditsAmount,
          'is_active': true,
          'is_expired': false,
          'is_exhausted': slotsLeft <= 0,
          'already_claimed': usedByDevice >= cfg.maxPerDevice,
          'device_redemptions_used': usedByDevice,
          'max_redemptions_per_device': cfg.maxPerDevice,
          'slots_used': cfg.slotsUsed,
          'max_total_slots': cfg.maxTotalSlots,
          'slots_remaining': slotsLeft,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        },
      );
    }

    if (options.path.endsWith('/functions/v1/flac-download')) {
      if (edgeFunctionReturns404) {
        return ResponseBody.fromString(
          jsonEncode({
            'code': 'NOT_FOUND',
            'message': 'Requested function was not found',
          }),
          404,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        );
      }
      final uid = (options.headers['X-Skift-Device-UID'] ??
              body['deviceUid'] ??
              '')
          .toString()
          .trim();
      final bal = deviceBalances[uid] ?? 0;
      if (uid.length < 6) {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': false,
            'code': 'auth_required',
            'error': 'Sign in or redeem a free credit code.',
          }),
          401,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        );
      }
      if (bal < 1) {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': false,
            'code': 'insufficient_credits',
            'balance': 0,
            'error': 'Insufficient credits.',
          }),
          402,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        );
      }
      deviceBalances[uid] = bal - 1;
      return ResponseBody.fromBytes(
        flacBytes ?? Uint8List(0),
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/flac'],
          'x-skift-credits-remaining': ['${bal - 1}'],
          'x-skift-flac-grant-id': ['dev-grant-1'],
        },
      );
    }

    if (options.path.endsWith('/rest/v1/rpc/claim_flac_download_credit')) {
      final uid = (body['p_device_uid'] ?? '').toString().trim();
      final bal = deviceBalances[uid] ?? 0;
      if (bal < 1) {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': false,
            'code': 'insufficient_credits',
            'balance': 0,
            'error': 'Insufficient credits.',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        );
      }
      deviceBalances[uid] = bal - 1;
      return ResponseBody.fromString(
        jsonEncode({
          'ok': true,
          'mode': 'device',
          'grant_id': 'rpc-grant-1',
          'grant_token': 'rpc-token-abc',
          'balance_after': bal - 1,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        },
      );
    }

    if (options.path.endsWith('/rest/v1/rpc/finish_flac_download_grant')) {
      finishedGrants += 1;
      return ResponseBody.fromString(
        'true',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        },
      );
    }

    if (options.path.endsWith('/rest/v1/rpc/cancel_flac_download_grant')) {
      final uid = (body['p_device_uid'] ?? '').toString().trim();
      refundedGrants += 1;
      final restored = (deviceBalances[uid] ?? 0) + 1;
      deviceBalances[uid] = restored;
      return ResponseBody.fromString(
        jsonEncode({
          'ok': true,
          'balance_after': restored,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        },
      );
    }

    if (options.uri.toString().contains('free_test.flac')) {
      return ResponseBody.fromBytes(
        flacBytes ?? Uint8List(0),
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/flac'],
        },
      );
    }

    return ResponseBody.fromString('{}', 404);
  }

  @override
  void close({bool force = false}) {}
}

class _StubYtClient extends DirectYtMusicClient {
  _StubYtClient() : super();
}

class _StubLosslessClient extends DirectLosslessProvidersClient {
  _StubLosslessClient(this.streams) : super();

  final List<ResolvedAudioStream> streams;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  Uint8List makeValidFlacBytes({int totalBytes = 12 * 1024}) {
    final bytes = Uint8List(totalBytes);
    bytes[0] = 0x66;
    bytes[1] = 0x4C;
    bytes[2] = 0x61;
    bytes[3] = 0x43;
    return bytes;
  }

  const sampleTrack = MediaTrack(
    id: 'yt:free_credit_test',
    videoId: 'freeCredit1',
    title: 'Midnight Lossless',
    artist: 'Skift',
    album: 'Studio',
    durationSec: 200,
    provider: TrackProvider.ytmusic,
  );

  const sampleFlac = ResolvedAudioStream(
    id: 'tidal:free:1',
    url: 'https://audio.tidal.com/free_test.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'tidal',
    container: 'FLAC',
    bitrateKbps: 1100,
    sampleRateHz: 44100,
    bitDepth: 16,
    isLossless: true,
  );

  group('No-sign-in Free Credit Codes', () {
    test(
      'enforces per-device redemption limit and total slots, and allows guest FLAC download',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('skift_free_credits_');
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });

        final adapter = _DeviceCreditsServerAdapter(
          codes: {
            'FREE5': _MockFreeCreditCodeConfig(
              creditsAmount: 5,
              maxPerDevice: 2,
              maxTotalSlots: 3,
            ),
          },
          flacBytes: makeValidFlacBytes(),
        );

        final service = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = adapter,
        );

        // Device A redeems twice (maxPerDevice = 2)
        final r1 = await service.redeemFreeCreditCode(
          code: 'free5',
          deviceUid: 'device-alpha-001',
        );
        expect(r1.creditsAdded, 5);
        expect(r1.balanceAfter, 5);
        expect(r1.isDeviceTarget, isTrue);
        expect(r1.deviceRedemptionsRemaining, 1);

        final r2 = await service.redeemFreeCreditCode(
          code: 'FREE5',
          deviceUid: 'device-alpha-001',
        );
        expect(r2.balanceAfter, 10);
        expect(r2.deviceRedemptionsRemaining, 0);

        // 3rd attempt on Device A blocked by per-device limit
        await expectLater(
          service.redeemFreeCreditCode(
            code: 'FREE5',
            deviceUid: 'device-alpha-001',
          ),
          throwsA(
            isA<FlacDownloadCreditException>()
                .having((e) => e.code, 'code', 'device_limit_reached'),
          ),
        );

        // Device B uses the 3rd and final global slot
        final r3 = await service.redeemFreeCreditCode(
          code: 'FREE5',
          deviceUid: 'device-beta-002',
        );
        expect(r3.balanceAfter, 5);
        expect(r3.slotsRemaining, 0);

        // Device C blocked by total slots exhaustion
        await expectLater(
          service.redeemFreeCreditCode(
            code: 'FREE5',
            deviceUid: 'device-gamma-003',
          ),
          throwsA(
            isA<FlacDownloadCreditException>()
                .having((e) => e.code, 'code', 'code_exhausted'),
          ),
        );

        // Guest (session == null) spends 1 device credit on a FLAC download
        int? updatedBalance;
        final dlCtrl = MusicDownloadController(
          ytMusicClient: _StubYtClient(),
          losslessClient: _StubLosslessClient(const [sampleFlac]),
          readQuality: () => StreamQuality.lossless,
          readAuthSession: () => null,
          readDeviceUid: () async => 'device-alpha-001',
          readDeviceCreditBalance: () =>
              adapter.deviceBalances['device-alpha-001'] ?? 0,
          creditsService: service,
          onServerCreditsUpdated: (b) => updatedBalance = b,
          downloadsDirProvider: () async => tempDir,
        );
        addTearDown(dlCtrl.dispose);

        final dlRes = await dlCtrl.downloadTrack(
          sampleTrack,
          selectedStream: sampleFlac,
        );
        expect(dlRes.success, isTrue);
        expect(dlRes.remainingCredits, 9);
        expect(updatedBalance, 9);
      },
    );

    test(
      'falls back to RPC-authorized FLAC download on Edge Function 404 and refunds on invalid FLAC payload',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('skift_rpc_flac_');
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });

        // Case A: Edge Function returns 404 -> RPC claims credit, downloads real FLAC, finishes grant
        final okAdapter = _DeviceCreditsServerAdapter(
          codes: const {},
          flacBytes: makeValidFlacBytes(),
          edgeFunctionReturns404: true,
        )..deviceBalances['device-rpc-001'] = 5;

        final okService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = okAdapter,
        );
        final okCtrl = MusicDownloadController(
          ytMusicClient: _StubYtClient(),
          losslessClient: _StubLosslessClient(const [sampleFlac]),
          readQuality: () => StreamQuality.lossless,
          readAuthSession: () => null,
          readDeviceUid: () async => 'device-rpc-001',
          readDeviceCreditBalance: () =>
              okAdapter.deviceBalances['device-rpc-001'] ?? 0,
          creditsService: okService,
          downloadsDirProvider: () async => tempDir,
        );
        addTearDown(okCtrl.dispose);

        final okRes = await okCtrl.downloadTrack(
          sampleTrack,
          selectedStream: sampleFlac,
        );
        expect(okRes.success, isTrue);
        expect(okRes.remainingCredits, 4);
        expect(okAdapter.finishedGrants, 1);
        expect(okAdapter.refundedGrants, 0);

        // Case B: Upstream returns invalid (non-fLaC) bytes -> automatically refunds 1 credit
        final badAdapter = _DeviceCreditsServerAdapter(
          codes: const {},
          flacBytes: Uint8List.fromList(utf8.encode('not-a-flac-file')),
          edgeFunctionReturns404: true,
        )..deviceBalances['device-rpc-002'] = 5;

        final badService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = badAdapter,
        );
        final badCtrl = MusicDownloadController(
          ytMusicClient: _StubYtClient(),
          losslessClient: _StubLosslessClient(const [sampleFlac]),
          readQuality: () => StreamQuality.lossless,
          readAuthSession: () => null,
          readDeviceUid: () async => 'device-rpc-002',
          readDeviceCreditBalance: () =>
              badAdapter.deviceBalances['device-rpc-002'] ?? 0,
          creditsService: badService,
          downloadsDirProvider: () async => tempDir,
        );
        addTearDown(badCtrl.dispose);

        final badRes = await badCtrl.downloadTrack(
          sampleTrack,
          selectedStream: sampleFlac,
        );
        expect(badRes.success, isFalse);
        expect(badRes.remainingCredits, 5);
        expect(badAdapter.refundedGrants, 1);
        expect(badAdapter.deviceBalances['device-rpc-002'], 5);
      },
    );

    testWidgets(
      'Redeem Access Code lets guests switch to Free Credits and gain instant credits without signing in',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final adapter = _DeviceCreditsServerAdapter(
          codes: {
            'INSTANT7': _MockFreeCreditCodeConfig(
              creditsAmount: 7,
              maxPerDevice: 1,
              maxTotalSlots: 50,
            ),
          },
        );
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = adapter,
        );
        final authService = SkiftAuthService(storage: InMemoryAuthStorage());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              creditsServiceProvider.overrideWithValue(creditsService),
              authProvider.overrideWith(
                (_) => AuthController(authService, autoHydrate: false),
              ),
              creditsProvider.overrideWith(
                (_) => CreditsController(
                  service: creditsService,
                  readSession: () => null,
                  readDeviceUid: () async => 'device-widget-123',
                  autoRefresh: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Scroll to Redeem Access Code and open it
        final redeemRow = find.byKey(const Key('profile_exclusive_code_item'));
        await tester.scrollUntilVisible(redeemRow, 200);
        await tester.tap(redeemRow);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('exclusive_code_page')), findsOneWidget);
        expect(find.byKey(const Key('redeem_type_selector')), findsOneWidget);

        // Select "Free Credits" redemption type
        await tester.tap(find.byKey(const Key('redeem_type_free_credits')));
        await tester.pumpAndSettle();

        expect(find.text('Redeem Free Credits'), findsOneWidget);
        expect(find.text('0 Credits'), findsOneWidget);

        // Enter code and submit without signing in
        await tester.enterText(
          find.byKey(const Key('exclusive_code_input')),
          'INSTANT7',
        );
        await tester.tap(find.byKey(const Key('exclusive_code_submit_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('free_credits_code_feedback')),
          findsOneWidget,
        );
        expect(find.text('7 Credits'), findsOneWidget);

        // Duplicate redemption on same device is rejected
        await tester.enterText(
          find.byKey(const Key('exclusive_code_input')),
          'INSTANT7',
        );
        await tester.tap(find.byKey(const Key('exclusive_code_submit_button')));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('redemption limit'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Gift Card in Free Credits claims 1000 credits once per device out of 1000 slots',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final giftConfig = _MockFreeCreditCodeConfig(
          creditsAmount: 1000,
          maxPerDevice: 1,
          maxTotalSlots: 1000,
        );
        final adapter = _DeviceCreditsServerAdapter(
          codes: {kFreeCreditsGiftCode: giftConfig},
        );
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = adapter,
        );
        final authService = SkiftAuthService(storage: InMemoryAuthStorage());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              creditsServiceProvider.overrideWithValue(creditsService),
              authProvider.overrideWith(
                (_) => AuthController(authService, autoHydrate: false),
              ),
              creditsProvider.overrideWith(
                (_) => CreditsController(
                  service: creditsService,
                  readSession: () => null,
                  readDeviceUid: () async => 'device-gift-001',
                  autoRefresh: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final redeemRow = find.byKey(const Key('profile_exclusive_code_item'));
        await tester.scrollUntilVisible(redeemRow, 200);
        await tester.tap(redeemRow);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('redeem_type_free_credits')));
        await tester.pumpAndSettle();

        final giftCard = find.byKey(const Key('free_credits_gift_card'));
        final claimBtn =
            find.byKey(const Key('free_credits_gift_claim_button'));
        expect(giftCard, findsOneWidget);
        expect(claimBtn, findsOneWidget);
        expect(find.text('NEW USER GIFT'), findsOneWidget);
        expect(find.text('1,000 Free Credits'), findsOneWidget);
        expect(find.text('Claim Gift'), findsOneWidget);
        expect(find.textContaining('slots'), findsNothing);
        expect(find.textContaining('1x per device'), findsNothing);
        expect(find.text('1X PER DEVICE'), findsNothing);

        await tester.ensureVisible(claimBtn);
        await tester.tap(claimBtn);
        await tester.pumpAndSettle();

        expect(find.text('1000 Credits'), findsOneWidget);
        expect(find.text('Claimed'), findsOneWidget);
        expect(find.text('REDEEMED'), findsOneWidget);
        expect(find.text('Claim Gift'), findsNothing);
        expect(find.textContaining('slots'), findsNothing);

        // Server rejects repeat attempt from the same device even without local cache
        await expectLater(
          creditsService.redeemFreeCreditCode(
            code: kFreeCreditsGiftCode,
            deviceUid: 'device-gift-001',
          ),
          throwsA(
            isA<FlacDownloadCreditException>()
                .having((e) => e.code, 'code', 'device_limit_reached'),
          ),
        );

        // Second device claims cleanly against remaining 999 slots
        final r2 = await creditsService.redeemFreeCreditCode(
          code: kFreeCreditsGiftCode,
          deviceUid: 'device-gift-002',
        );
        expect(r2.creditsAdded, 1000);
        expect(r2.slotsRemaining, 998);
      },
    );
  });
}
