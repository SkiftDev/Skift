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
import 'package:skift_app/core/auth/qr_auth_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/account_settings_page.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/inline_svg_icons.dart';
import 'package:skift_app/shared/widgets/qr_code_painter.dart';
import 'package:skift_app/shared/widgets/tyfs_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _QrMockAdapter implements HttpClientAdapter {
  _QrMockAdapter(this._handler);

  final Map<String, dynamic> Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final res = _handler(options);
    final status = (res['status'] as int?) ?? 200;
    final body = res['body'];
    final headers = <String, List<String>>{
      Headers.contentTypeHeader: [
        body is String ? 'text/html; charset=utf-8' : Headers.jsonContentType,
      ],
      if (res['setCookie'] != null)
        'set-cookie': <String>[res['setCookie'].toString()],
    };
    final text = body is String ? body : jsonEncode(body);
    return ResponseBody.fromString(text, status, headers: headers);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('QR payload parser & ISO/IEC 18004 encoder', () {
    test('formats 6-character pairing codes cleanly', () {
      expect(QrCodePayloadParser.formatPairingInput('k7p4xm'), 'K7P-4XM');
      expect(QrCodePayloadParser.formatPairingInput('a1-b2 c3z9'), 'A1B-2C3');
      expect(QrCodePayloadParser.pairingCharCount('K7P-4XM'), 6);
    });

    test('parses QR URLs, /qr/ paths, ?code= params, and raw codes', () {
      final fromQrUrl = QrCodePayloadParser.parseInput(
        'https://larrbi.app/qr.php?q=abcdef1234567890abcdef12',
      );
      expect(fromQrUrl, isNotNull);
      expect(fromQrUrl!.token, 'abcdef1234567890abcdef12');
      expect(fromQrUrl.isShortCode, isFalse);
      expect(fromQrUrl.originBaseUrl, 'https://larrbi.app');

      final fromShortUrl = QrCodePayloadParser.parseInput(
        'https://larrbi.app/qr/k7p4xm',
      );
      expect(fromShortUrl, isNotNull);
      expect(fromShortUrl!.token, 'K7P-4XM');
      expect(fromShortUrl.isShortCode, isTrue);

      final fromRawCode = QrCodePayloadParser.parseInput('k7p-4xm');
      expect(fromRawCode, isNotNull);
      expect(fromRawCode!.token, 'K7P-4XM');
      expect(fromRawCode.isShortCode, isTrue);

      expect(QrCodePayloadParser.parseInput('abc'), isNull);
    });

    test('encodes valid QR matrix with finder patterns and dark module', () {
      final matrix = SkiftQrMatrix.encode('https://larrbi.app/login.php?qr=1');
      expect(matrix.size, greaterThanOrEqualTo(21));
      // Top-left finder corners must be dark
      expect(matrix.isDark(0, 0), isTrue);
      expect(matrix.isDark(0, 6), isTrue);
      expect(matrix.isDark(6, 0), isTrue);
      expect(matrix.isDark(3, 3), isTrue);
      // Fixed dark module at (size - 8, 8)
      expect(matrix.isDark(matrix.size - 8, 8), isTrue);
    });
  });

  group('CLOUD badge, Account Settings, and QR Device Login UI', () {
    testWidgets(
      'displays CLOUD badge with cloud storage SVG, Account Settings + 3 quick buttons, and supports email/password change',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final storage = InMemoryAuthStorage();
        final authService = SkiftAuthService(storage: storage);
        final session = await authService.signUpWithEmail(
          fullName: 'Maya Chen',
          email: 'maya@gmail.com',
          password: 'InitialPassword!1',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(authService),
              authProvider.overrideWith(
                (ref) => AuthController(
                  authService,
                  initialSession: session,
                  autoHydrate: false,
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

        // 1. CLOUD indicator + cloud storage SVG icon, no legacy SKIFT / Edit profile / Sign out
        expect(find.text('CLOUD'), findsOneWidget);
        expect(find.text('SKIFT'), findsNothing);
        expect(
          find.byKey(const Key('profile_account_cloud_icon')),
          findsOneWidget,
        );
        expect(find.text('Edit profile'), findsNothing);
        expect(find.text('Sign out'), findsNothing);

        // 2. Main "Account Settings" button + 3 quick access buttons
        expect(
          find.byKey(const Key('profile_account_settings_button')),
          findsOneWidget,
        );
        expect(find.text('Account Settings'), findsOneWidget);
        expect(
          find.byKey(const Key('profile_quick_qr_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('profile_quick_cloud_sync_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('profile_quick_security_button')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // 3. Open Account Settings and change email
        await tester.tap(
          find.byKey(const Key('profile_account_settings_button')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('account_settings_page')), findsOneWidget);

        await tester.tap(find.byKey(const Key('account_change_email_row')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('account_change_email_sheet')),
          findsOneWidget,
        );

        // Wrong current password rejected
        await tester.enterText(
          find.byKey(const Key('account_new_email_field')),
          'maya.cloud@outlook.com',
        );
        await tester.enterText(
          find.byKey(const Key('account_email_current_password_field')),
          'WrongPass!9',
        );
        await tester.tap(find.byKey(const Key('account_change_email_save')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('account_change_email_error')),
          findsOneWidget,
        );

        // Correct current password succeeds
        await tester.enterText(
          find.byKey(const Key('account_email_current_password_field')),
          'InitialPassword!1',
        );
        await tester.tap(find.byKey(const Key('account_change_email_save')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('account_change_email_sheet')),
          findsNothing,
        );
        expect(find.text('maya.cloud@outlook.com'), findsWidgets);

        // 4. Change password in Account Settings
        await tester.scrollUntilVisible(
          find.byKey(const Key('account_change_password_row')),
          250,
          scrollable: find.descendant(
            of: find.byKey(const Key('account_settings_scroll_view')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account_change_password_row')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('account_change_password_sheet')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('account_current_password_field')),
          'InitialPassword!1',
        );
        await tester.enterText(
          find.byKey(const Key('account_new_password_field')),
          'UpdatedCloud!2026',
        );
        await tester.enterText(
          find.byKey(const Key('account_confirm_password_field')),
          'UpdatedCloud!2026',
        );
        await tester.tap(find.byKey(const Key('account_change_password_save')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('account_change_password_sheet')),
          findsNothing,
        );

        // Confirm new credentials actually authenticate against vault
        final verified = await authService.signInWithEmail(
          email: 'maya.cloud@outlook.com',
          password: 'UpdatedCloud!2026',
        );
        expect(verified.user.email, 'maya.cloud@outlook.com');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'QR quick access button completes full 3-step inspect -> confirm -> approve flow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final storage = InMemoryAuthStorage();
        final authService = SkiftAuthService(storage: storage);
        final session = await authService.signUpWithEmail(
          fullName: 'Alex Nova',
          email: 'alex@gmail.com',
          password: 'ValidPassword!99',
        );

        final adapter = _QrMockAdapter((options) {
          final path = options.path;
          final action = options.queryParameters['action'];
          if (path.endsWith('/qr.php')) {
            return <String, dynamic>{
              'status': 200,
              'body': '<input type="hidden" name="csrf_token" value="csrf_ok_123" />',
              'setCookie': 'AETHERFX_SESS=sess_abc; Path=/; HttpOnly',
            };
          }
          if (path.endsWith('/api-qr-auth.php') && action == 'inspect') {
            return <String, dynamic>{
              'status': 200,
              'body': <String, dynamic>{
                'ok': true,
                'qrId': 'qr_session_deadbeef1234',
                'shortCode': 'K7P-4XM',
                'device': 'Chrome on Windows',
                'ip': '192.168.1.42',
                'expiresIn': 165,
              },
            };
          }
          if (path.endsWith('/api-qr-auth.php') && action == 'decide') {
            return <String, dynamic>{
              'status': 200,
              'body': <String, dynamic>{
                'ok': true,
                'status': 'approved',
              },
            };
          }
          return <String, dynamic>{
            'status': 200,
            'body': <String, dynamic>{'ok': true},
          };
        });

        final qrService = QrAuthService(
          config: const SkiftAppConfig(
            apiBaseUrl: 'https://larrbi.app',
            webDomainUrl: 'https://larrbi.app',
          ),
          dio: Dio()..httpClientAdapter = adapter,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(authService),
              qrAuthServiceProvider.overrideWithValue(qrService),
              authProvider.overrideWith(
                (ref) => AuthController(
                  authService,
                  initialSession: session,
                  autoHydrate: false,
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

        // Tap QR quick button
        await tester.tap(find.byKey(const Key('profile_quick_qr_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_device_login_sheet')), findsOneWidget);
        expect(find.text('SKIFT QR AUTH'), findsNothing);
        expect(find.byKey(const Key('qr_paste_icon_svg')), findsOneWidget);
        final codeFieldSize =
            tester.getSize(find.byKey(const Key('qr_manual_code_field')));
        final pasteBtnSize =
            tester.getSize(find.byKey(const Key('qr_paste_code_button')));
        expect(codeFieldSize.height, 46.0);
        expect(pasteBtnSize.height, 46.0);

        // Switch to Web Login QR tab and confirm QR view renders with SVG triangle Skift logo (no LB text)
        await tester.tap(find.byKey(const Key('qr_mode_web_qr_tab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_web_portal_code')), findsOneWidget);
        expect(find.byKey(const Key('qr_center_app_icon_badge')), findsOneWidget);
        expect(find.byKey(const Key('qr_center_skift_logo_svg')), findsOneWidget);
        expect(find.text('LB'), findsNothing);
        final logoFile = File(kSkiftLogoMarkAsset);
        expect(logoFile.existsSync(), isTrue);
        final logoSvg = logoFile.readAsStringSync();
        expect(logoSvg, isNot(contains('<filter')));
        expect(kInlineSvgIcons.containsKey(kSkiftLogoMarkAsset), isTrue);

        // Switch back to Approve Device tab
        await tester.tap(find.byKey(const Key('qr_mode_approve_tab')));
        await tester.pumpAndSettle();

        // Enter 6-character pairing code (auto-formats to K7P-4XM)
        await tester.enterText(
          find.byKey(const Key('qr_manual_code_field')),
          'k7p4xm',
        );
        await tester.pump();
        expect(find.text('6 / 6'), findsOneWidget);

        // Verify -> Inspect -> Confirm step
        await tester.tap(find.byKey(const Key('qr_verify_code_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_confirm_step')), findsOneWidget);
        expect(find.text('Chrome on Windows'), findsOneWidget);
        expect(find.text('192.168.1.42'), findsOneWidget);

        // Approve -> Done step
        await tester.tap(find.byKey(const Key('qr_approve_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_done_step')), findsOneWidget);
        expect(find.text('Device signed in!'), findsOneWidget);

        // Verify exact protocol actions were hit
        expect(
          adapter.requests.any((r) => r.queryParameters['action'] == 'inspect'),
          isTrue,
        );
        expect(
          adapter.requests.any((r) => r.queryParameters['action'] == 'decide'),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AccountSettingsPage omits Cloud Synced microtext and adapts surfaces, chips, avatar, and rows in minimal themes',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final storage = InMemoryAuthStorage();
        final authService = SkiftAuthService(storage: storage);
        final now = DateTime.utc(2026, 6, 15, 10, 30);
        final cloudSession = AuthSession(
          user: SkiftUser(
            id: 'usr-cloud-minimal-1',
            displayName: 'Maya Chen',
            email: 'maya@gmail.com',
            provider: AuthProviderType.email,
            syncMode: AccountSyncMode.cloudSynced,
            isVerified: true,
            createdAt: now,
            lastLoginAt: now,
          ),
          accessToken: 'tok-test',
          signedInAt: now,
        );

        final minimalCases = <(ThemeData, SkiftThemeTokens)>[
          (SkiftTheme.dark(minimal: true), SkiftThemeTokens.darkMinimal),
          (SkiftTheme.light(minimal: true), SkiftThemeTokens.lightMinimal),
        ];

        for (var idx = 0; idx < minimalCases.length; idx++) {
          final (theme, expectedTokens) = minimalCases[idx];
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<int>(idx),
              overrides: [
                authServiceProvider.overrideWithValue(authService),
                authProvider.overrideWith(
                  (ref) => AuthController(
                    authService,
                    initialSession: cloudSession,
                    autoHydrate: false,
                  ),
                ),
              ],
              child: MaterialApp(
                theme: theme,
                home: const AccountSettingsPage(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Account Settings'), findsOneWidget);
          expect(find.text('CLOUD SYNCED'), findsNothing);
          expect(find.text('Cloud Synced'), findsNothing);
          expect(find.text('LOCAL VAULT'), findsNothing);
          expect(find.text('OAUTH CONNECTED'), findsNothing);

          // Top bar header icon renders directly on the page body (no wrapper box)
          final isDark = theme.brightness == Brightness.dark;
          final headerIcon = tester.widget<SizedBox>(
            find.byKey(const Key('account_settings_header_icon')),
          );
          expect(headerIcon.width, 24);
          expect(headerIcon.height, 24);

          // Hero identity card uses clean iOS 26 obsidian glass surface
          final heroCard = tester.widget<Container>(
            find.byKey(const Key('account_identity_hero_card')),
          );
          final heroDecor = heroCard.decoration! as BoxDecoration;
          expect(heroDecor.borderRadius, BorderRadius.circular(24));

          // Verified and Joined status chips keep their original colors
          final chipText = tester.widget<Text>(
            find.descendant(
              of: find.byKey(const Key('account_email_status_chip')),
              matching: find.text('EMAIL VERIFIED'),
            ),
          );
          expect(chipText.style?.color, const Color(0xFF4ADE80));

          final joinedText = tester.widget<Text>(
            find.descendant(
              of: find.byKey(const Key('account_joined_chip')),
              matching: find.byType(Text),
            ),
          );
          expect(joinedText.style?.color, expectedTokens.inkMuted);

          // Profile avatar ring stays in its original gradient colors
          final avatarContainer = tester.widget<Container>(
            find
                .descendant(
                  of: find.byType(TyfsAvatarBadge),
                  matching: find.byType(Container),
                )
                .first,
          );
          final avatarGradient =
              (avatarContainer.decoration! as BoxDecoration).gradient!
                  as LinearGradient;
          expect(
            avatarGradient.colors,
            const [
              Color(0xFFFFD8BE),
              Color(0xFFFF9A5C),
              Color(0xFFFF5A1F),
            ],
          );

          // Non-destructive action rows render Aether iOS 28 SVGs tinted in monochrome ink
          final emailRowSvg = tester.widget<SvgPicture>(
            find
                .descendant(
                  of: find.byKey(const Key('account_change_email_row')),
                  matching: find.byType(SvgPicture),
                )
                .first,
          );
          expect(
            emailRowSvg.colorFilter,
            ColorFilter.mode(
              isDark ? const Color(0xFFF5F6F8) : expectedTokens.ink,
              BlendMode.srcIn,
            ),
          );

          // Destructive sign-out row uses tokens.danger
          await tester.scrollUntilVisible(
            find.byKey(const Key('account_sign_out_button')),
            300,
            scrollable: find.descendant(
              of: find.byKey(const Key('account_settings_scroll_view')),
              matching: find.byType(Scrollable),
            ),
          );
          await tester.pumpAndSettle();
          final signOutSvg = tester.widget<SvgPicture>(
            find
                .descendant(
                  of: find.byKey(const Key('account_sign_out_button')),
                  matching: find.byType(SvgPicture),
                )
                .first,
          );
          expect(
            signOutSvg.colorFilter,
            ColorFilter.mode(expectedTokens.danger, BlendMode.srcIn),
          );
        }
      },
    );
  });
}
