import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/auth/auth_models.dart';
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
import 'package:skift_app/shared/widgets/download_quality_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ServerCreditsAdapter implements HttpClientAdapter {
  _ServerCreditsAdapter({
    required this.initialBalance,
    required this.flacBytes,
  }) : balance = initialBalance;

  final int initialBalance;
  final Uint8List flacBytes;
  int balance;
  final Set<String> redeemedCodes = <String>{};
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final auth = (options.headers['Authorization'] ?? '').toString();
    if (!auth.startsWith('Bearer jwt_')) {
      return ResponseBody.fromString(
        jsonEncode(<String, dynamic>{
          'ok': false,
          'code': 'auth_required',
          'error': 'Sign in to your Skift Cloud account to download FLAC audio.',
        }),
        401,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }

    if (options.path.endsWith('/rest/v1/rpc/get_my_credits')) {
      return ResponseBody.fromString(
        jsonEncode(<String, dynamic>{
          'balance': balance,
          'lifetime_earned': initialBalance,
          'lifetime_spent': initialBalance - balance,
          'updated_at': DateTime.utc(2026, 12, 10, 15, 0).toIso8601String(),
          'transactions': [
            <String, dynamic>{
              'id': 'tx_welcome_1',
              'delta': initialBalance > 0 ? initialBalance : 1,
              'balance_after': initialBalance > 0 ? initialBalance : 1,
              'reason': 'purchase',
              'created_at': DateTime.utc(2026, 12, 9, 12, 0).toIso8601String(),
            },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }

    if (options.path.endsWith('/rest/v1/rpc/redeem_promo_code')) {
      final rawBody = options.data is Map
          ? Map<String, dynamic>.from(options.data as Map)
          : const <String, dynamic>{};
      final code = (rawBody['p_code'] ?? '').toString().trim().toUpperCase();
      if (code != 'LARRBI10') {
        return ResponseBody.fromString(
          jsonEncode(<String, dynamic>{
            'ok': false,
            'code': 'invalid_code',
            'error': 'Promo code not found or no longer active.',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      if (redeemedCodes.contains(code)) {
        return ResponseBody.fromString(
          jsonEncode(<String, dynamic>{
            'ok': false,
            'code': 'already_redeemed',
            'error': 'You have already redeemed this promo code.',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      redeemedCodes.add(code);
      balance += 10;
      return ResponseBody.fromString(
        jsonEncode(<String, dynamic>{
          'ok': true,
          'code': code,
          'credits_added': 10,
          'balance_after': balance,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }

    if (options.path.endsWith('/functions/v1/flac-download')) {
      if (balance < 1) {
        return ResponseBody.fromString(
          jsonEncode(<String, dynamic>{
            'ok': false,
            'code': 'insufficient_credits',
            'balance': 0,
            'required': 1,
            'error':
                'Insufficient credits. 1 credit is required per FLAC download.',
          }),
          402,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      balance -= 1;
      return ResponseBody.fromBytes(
        flacBytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/flac'],
          Headers.contentLengthHeader: [flacBytes.length.toString()],
          'x-skift-credits-remaining': [balance.toString()],
          'x-skift-flac-grant-id': ['grant_server_001'],
        },
      );
    }

    return ResponseBody.fromString('{"error":"not_found"}', 404);
  }

  @override
  void close({bool force = false}) {}
}

class _StubYtClient extends DirectYtMusicClient {
  _StubYtClient(this.formats);
  final List<ResolvedAudioStream> formats;

  @override
  Future<List<ResolvedAudioStream>> resolveAllAudioFormats(
    String videoId, {
    bool bypassCache = false,
  }) async =>
      formats;

  @override
  Future<ResolvedAudioStream?> resolveAudioStream(
    String videoId, {
    StreamQuality quality = StreamQuality.auto,
    bool bypassCache = false,
  }) async =>
      formats.isNotEmpty ? formats.first : null;
}

class _StubLosslessClient extends DirectLosslessProvidersClient {
  _StubLosslessClient(this.formats);
  final List<ResolvedAudioStream> formats;

  @override
  Future<List<ResolvedAudioStream>> discoverAllProviderStreams({
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async =>
      formats;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const sampleTrack = MediaTrack(
    id: 'ytm_flac_credit_track',
    title: 'Midnight Echo',
    artist: 'Skift Ensemble',
    album: 'Studio Sessions',
    provider: TrackProvider.ytmusic,
    videoId: 'dQw4w9WgXcQ',
    durationSec: 210,
  );

  const sampleFlacStream = ResolvedAudioStream(
    id: 'flac:arcod:99',
    url: 'https://api.arcod.xyz/tracks/99.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'flac_arcod',
    providerId: 'arcod',
    providerLabel: 'Arcod (Qobuz)',
    container: 'FLAC',
    bitrateKbps: 1024,
    sampleRateHz: 44100,
    bitDepth: 16,
    contentLength: 16 * 1024,
    isLossless: true,
  );

  AuthSession makeCloudSession() => AuthSession(
        user: SkiftUser(
          id: 'cloud_user_42',
          displayName: 'Maya Chen',
          email: 'maya@larrbi.app',
          provider: AuthProviderType.email,
          createdAt: DateTime.utc(2026, 2, 1),
          lastLoginAt: DateTime.utc(2026, 12, 10),
          syncMode: AccountSyncMode.cloudSynced,
          isVerified: true,
        ),
        accessToken: 'jwt_cloud_verified_token',
        signedInAt: DateTime.utc(2026, 12, 10),
      );

  Uint8List makeValidFlacBytes() {
    final bytes = Uint8List(16 * 1024);
    bytes[0] = 0x66; // f
    bytes[1] = 0x4C; // L
    bytes[2] = 0x61; // a
    bytes[3] = 0x43; // C
    return bytes;
  }

  group('Server-authoritative FLAC download credits', () {
    test(
      'blocks unlogged-in guests and local-only sessions from downloading FLAC',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('skift_guest_flac_');
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });

        final adapter = _ServerCreditsAdapter(
          initialBalance: 5,
          flacBytes: makeValidFlacBytes(),
        );
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = adapter,
        );

        // 1. Unlogged-in guest
        final guestCtrl = MusicDownloadController(
          ytMusicClient: _StubYtClient(const []),
          losslessClient: _StubLosslessClient(const [sampleFlacStream]),
          readQuality: () => StreamQuality.lossless,
          readAuthSession: () => null,
          creditsService: creditsService,
          downloadsDirProvider: () async => tempDir,
        );
        addTearDown(guestCtrl.dispose);

        final guestRes = await guestCtrl.downloadTrack(
          sampleTrack,
          selectedStream: sampleFlacStream,
        );
        expect(guestRes.success, isFalse);
        expect(guestRes.requiresSignIn, isTrue);
        expect(adapter.requests, isEmpty);
        expect(guestCtrl.state.isDownloaded(sampleTrack), isFalse);

        // 2. Local-only (non-cloud) session cannot bypass server gate
        final localSession = AuthSession(
          user: SkiftUser(
            id: 'local_user_1',
            displayName: 'Local',
            email: 'local@larrbi.app',
            provider: AuthProviderType.email,
            createdAt: DateTime.utc(2026, 1, 1),
            lastLoginAt: DateTime.utc(2026, 1, 1),
            syncMode: AccountSyncMode.localVault,
          ),
          accessToken: 'skift_local_fake',
          signedInAt: DateTime.utc(2026, 1, 1),
        );
        final localCtrl = MusicDownloadController(
          ytMusicClient: _StubYtClient(const []),
          losslessClient: _StubLosslessClient(const [sampleFlacStream]),
          readQuality: () => StreamQuality.lossless,
          readAuthSession: () => localSession,
          creditsService: creditsService,
          downloadsDirProvider: () async => tempDir,
        );
        addTearDown(localCtrl.dispose);

        final localRes = await localCtrl.downloadTrack(
          sampleTrack,
          selectedStream: sampleFlacStream,
        );
        expect(localRes.success, isFalse);
        expect(localRes.requiresSignIn, isTrue);
        expect(adapter.requests, isEmpty);
      },
    );

    test(
      'server returns 402 insufficient_credits when balance is 0, and deducts exactly 1 credit when balance >= 1',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('skift_cloud_flac_');
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });

        final session = makeCloudSession();

        // Case A: 0 credits -> HTTP 402 rejected server-side
        final zeroAdapter = _ServerCreditsAdapter(
          initialBalance: 0,
          flacBytes: makeValidFlacBytes(),
        );
        final zeroCreditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = zeroAdapter,
        );
        int? observedZeroBalance;
        final zeroCtrl = MusicDownloadController(
          ytMusicClient: _StubYtClient(const []),
          losslessClient: _StubLosslessClient(const [sampleFlacStream]),
          readQuality: () => StreamQuality.lossless,
          readAuthSession: () => session,
          creditsService: zeroCreditsService,
          onServerCreditsUpdated: (bal) => observedZeroBalance = bal,
          downloadsDirProvider: () async => tempDir,
        );
        addTearDown(zeroCtrl.dispose);

        final zeroRes = await zeroCtrl.downloadTrack(
          sampleTrack,
          selectedStream: sampleFlacStream,
        );
        expect(zeroRes.success, isFalse);
        expect(zeroRes.insufficientCredits, isTrue);
        expect(observedZeroBalance, 0);
        expect(zeroCtrl.state.isDownloaded(sampleTrack), isFalse);

        // Case B: 3 credits -> succeeds via Edge Function, saves .flac, balance 3 -> 2
        final fundedAdapter = _ServerCreditsAdapter(
          initialBalance: 3,
          flacBytes: makeValidFlacBytes(),
        );
        final fundedService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = fundedAdapter,
        );
        int? updatedBalance;
        final fundedCtrl = MusicDownloadController(
          ytMusicClient: _StubYtClient(const []),
          losslessClient: _StubLosslessClient(const [sampleFlacStream]),
          readQuality: () => StreamQuality.lossless,
          readAuthSession: () => session,
          creditsService: fundedService,
          onServerCreditsUpdated: (bal) => updatedBalance = bal,
          downloadsDirProvider: () async => tempDir,
        );
        addTearDown(fundedCtrl.dispose);

        final okRes = await fundedCtrl.downloadTrack(
          sampleTrack,
          selectedStream: sampleFlacStream,
        );
        expect(okRes.success, isTrue);
        expect(okRes.remainingCredits, 2);
        expect(updatedBalance, 2);
        expect(fundedAdapter.balance, 2);
        expect(
          fundedAdapter.requests.any(
            (r) =>
                r.path.endsWith('/functions/v1/flac-download') &&
                r.headers['Authorization'] == 'Bearer jwt_cloud_verified_token',
          ),
          isTrue,
        );
        expect(okRes.record?.filePath, endsWith('.flac'));
        expect(File(okRes.record!.filePath).existsSync(), isTrue);
      },
    );
  });

  group('Credits UI in Account & Menu and DownloadQualitySheet', () {
    testWidgets(
      'displays live credit balance in Account & Menu and opens CreditsSheet with server ledger',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final session = makeCloudSession();
        final adapter = _ServerCreditsAdapter(
          initialBalance: 5,
          flacBytes: makeValidFlacBytes(),
        );
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: Dio()..httpClientAdapter = adapter,
        );
        final authService = SkiftAuthService(storage: InMemoryAuthStorage());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(authService),
              creditsServiceProvider.overrideWithValue(creditsService),
              authProvider.overrideWith(
                (_) => AuthController(
                  authService,
                  initialSession: session,
                  autoHydrate: false,
                ),
              ),
              creditsProvider.overrideWith(
                (_) => CreditsController(
                  service: creditsService,
                  readSession: () => session,
                  autoRefresh: true,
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

        // Credit balance bar visible inside Account & Menu (without redundant subtext)
        expect(
          find.byKey(const Key('profile_credits_balance_bar')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('profile_credits_icon')), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('profile_credits_balance_text')),
              )
              .data,
          '5',
        );
        expect(find.text('5 Credits'), findsNothing);
        expect(find.text('1 credit = 1 FLAC download'), findsNothing);
        // Classic UI settings rows omit sub-texts for cleaner UI/UX
        expect(
          find.text('Theme, surface preview & color palette'),
          findsNothing,
        );
        expect(find.text('Support Skift development'), findsNothing);
        expect(find.text('Play tactile sound on icon clicks'), findsNothing);
        expect(find.text('Sounds'), findsOneWidget);

        // Tap credit bar -> opens full CreditsSheet without "BALANCE & ACTIVITY"
        await tester.tap(find.byKey(const Key('profile_credits_balance_bar')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('credits_sheet')), findsOneWidget);
        expect(find.text('BALANCE & ACTIVITY'), findsNothing);
        expect(find.text('5'), findsWidgets);
        expect(find.text('Credits Purchase'), findsOneWidget);

        // Redeem promotional code -> credits added & duplicate redemption blocked
        expect(find.byKey(const Key('credits_redeem_card')), findsOneWidget);
        expect(find.byKey(const Key('credits_redeem_icon')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('credits_redeem_code_input')),
          'skift10',
        );
        await tester.tap(find.byKey(const Key('credits_redeem_submit_button')));
        await tester.pumpAndSettle();
        expect(find.text('15'), findsWidgets);
        expect(find.text('+10 credits added to your balance.'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('credits_redeem_code_input')),
          'LARRBI10',
        );
        await tester.tap(find.byKey(const Key('credits_redeem_submit_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('You have already redeemed this promo code.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DownloadQualitySheet gates FLAC downloads for guests while allowing free YouTube downloads',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const ytOpus = ResolvedAudioStream(
          id: 'yt:251',
          url: 'https://yt.example/251.webm',
          mimeType: 'audio/webm',
          codec: 'OPUS',
          source: 'youtube',
          container: 'WEBM',
          bitrateKbps: 160,
          sampleRateHz: 48000,
        );

        final dlCtrl = MusicDownloadController(
          ytMusicClient: _StubYtClient(const [ytOpus]),
          losslessClient: _StubLosslessClient(const [sampleFlacStream]),
          readQuality: () => StreamQuality.lossless,
          readAuthSession: () => null,
        );

        final authService = SkiftAuthService(storage: InMemoryAuthStorage());
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
        );

        ResolvedAudioStream? picked;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicDownloadProvider.overrideWith((_) => dlCtrl),
              authProvider.overrideWith(
                (_) => AuthController(authService, autoHydrate: false),
              ),
              creditsProvider.overrideWith(
                (_) => CreditsController(
                  service: creditsService,
                  readSession: () => null,
                  autoRefresh: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () async {
                      picked = await DownloadQualitySheet.show(
                        context,
                        track: sampleTrack,
                      );
                    },
                    child: const Text('Open Picker'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Picker'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('download_quality_flac_credits_banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('download_quality_sign_in_button')),
          findsOneWidget,
        );
        expect(find.text('1 CR'), findsNothing);
        final creditCostBadge = find.byKey(
          Key('download_quality_credit_cost_${sampleFlacStream.stableId}'),
        );
        expect(creditCostBadge, findsOneWidget);
        expect(
          find.descendant(
            of: creditCostBadge,
            matching: find.byType(SvgPicture),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: creditCostBadge,
            matching: find.text('1'),
          ),
          findsOneWidget,
        );

        // Selecting free YouTube format still returns the stream immediately
        await tester.tap(
          find.byKey(const Key('download_quality_option_yt:251')),
        );
        await tester.pumpAndSettle();
        expect(picked?.stableId, 'yt:251');
        expect(tester.takeException(), isNull);
      },
    );
  });
}
