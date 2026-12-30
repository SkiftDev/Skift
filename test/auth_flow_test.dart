import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/auth/auth_crypto.dart';
import 'package:skift_app/core/auth/auth_models.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/auth/oauth_config.dart';
import 'package:skift_app/core/auth/social_oauth_service.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/spotify/spotify_playlist_sync_service.dart';
import 'package:skift_app/core/spotify/spotify_web_session_service.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/auth/auth_screen.dart';
import 'package:skift_app/features/auth/widgets/auth_brand_artwork.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/features/profile/profile_avatar_picker_sheet.dart';
import 'package:skift_app/core/models/profile_avatars.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDioAdapter implements HttpClientAdapter {
  _MockDioAdapter(this.handler);

  final Map<String, dynamic> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final payload = handler(options);
    final bytes = utf8.encode(jsonEncode(payload));
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: const {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

SkiftAuthService _createMockedAuthService({
  InMemoryAuthStorage? storage,
  List<Uri>? capturedAuthUris,
  bool tamperState = false,
}) {
  final captured = capturedAuthUris ?? <Uri>[];
  final dio = Dio()
    ..httpClientAdapter = _MockDioAdapter((options) {
      final url = options.uri.toString();
      if (url.contains('oauth2.googleapis.com/token')) {
        return {
          'access_token': 'google_access_tok_123',
          'refresh_token': 'google_refresh_tok_456',
          'expires_in': 3600,
        };
      }
      if (url.contains('googleapis.com/oauth2/v3/userinfo')) {
        return {
          'sub': 'g_998877',
          'name': 'Adam William',
          'given_name': 'Adam',
          'family_name': 'William',
          'email': 'adam.william@gmail.com',
          'email_verified': true,
        };
      }
      if (url.contains('graph.facebook.com/v19.0/me')) {
        return {
          'id': 'fb_445566',
          'name': 'Maya Rivera',
          'first_name': 'Maya',
          'last_name': 'Rivera',
          'email': 'maya.rivera@example.com',
        };
      }
      if (url.contains('accounts.spotify.com/api/token')) {
        return {
          'access_token': 'sp_access_tok_789',
          'refresh_token': 'sp_refresh_tok_000',
          'expires_in': 3600,
        };
      }
      if (url.contains('api.spotify.com/v1/me')) {
        return {
          'id': 'sp_user_42',
          'display_name': 'DJ Skift',
          'email': 'dj.skift@spotify.example',
          'images': const <Map<String, dynamic>>[],
        };
      }
      throw StateError('Unexpected HTTP URL in mock adapter: $url');
    });

  final social = SocialOAuthService(
    config: const SkiftOAuthConfig(
      googleClientId: 'test-google-client-id',
      facebookAppId: 'test-facebook-app-id',
      spotifyClientId: 'test-spotify-client-id',
    ),
    dio: dio,
    launcher: ({
      required String url,
      required String callbackUrlScheme,
    }) async {
      final authUri = Uri.parse(url);
      captured.add(authUri);
      final state = tamperState
          ? 'tampered_state'
          : (authUri.queryParameters['state'] ?? '');
      final redirectUri = authUri.queryParameters['redirect_uri'] ?? '';

      if (authUri.host.contains('facebook.com')) {
        return '$redirectUri#access_token=fb_client_tok_321&expires_in=3600&state=$state';
      }
      return '$redirectUri?code=auth_code_xyz&state=$state';
    },
  );

  return SkiftAuthService(
    storage: storage ?? InMemoryAuthStorage(),
    socialOAuth: social,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final provider in AuthProviderType.values.where(
    (provider) => provider != AuthProviderType.email,
  )) {
    test(
        '${provider.displayName} prompts once and restores the icon after sign-out',
        () async {
      final service = _createMockedAuthService();
      final first = await service.signInWithSocial(provider);
      expect(await ProfileAvatarPickerSheet.shouldPromptForUser(first.user),
          isTrue);
      await ProfileAvatarPickerSheet.markPromptedForUser(first.user.id);
      expect(await ProfileAvatarPickerSheet.shouldPromptForUser(first.user),
          isFalse);
      final uri = SkiftProfileAvatars.catalog.last.uri;
      await service.updateAvatarUrl(first, uri);
      await service.signOut();
      final next = await service.signInWithSocial(provider);
      expect(next.user.avatarUrl, uri);
      expect((await service.hydrateSession())?.user.avatarUrl, uri);
    });
  }

  group('AuthCrypto pure logic', () {
    test(
        'PBKDF2 password hash is deterministic per salt and constant-time verifiable',
        () {
      const saltA = '00112233445566778899aabbccddeeff';
      const saltB = 'ffeeddccbbaa99887766554433221100';

      final hash1 = AuthCrypto.derivePasswordHash('Skift#2026!', saltA,
          iterations: 2000,);
      final hash2 = AuthCrypto.derivePasswordHash('Skift#2026!', saltA,
          iterations: 2000,);
      final hashDifferentSalt = AuthCrypto.derivePasswordHash(
          'Skift#2026!', saltB,
          iterations: 2000,);
      final hashWrongPass = AuthCrypto.derivePasswordHash('WrongPass123', saltA,
          iterations: 2000,);

      expect(hash1.length, 64);
      expect(AuthCrypto.constantTimeEquals(hash1, hash2), isTrue);
      expect(AuthCrypto.constantTimeEquals(hash1, hashDifferentSalt), isFalse);
      expect(AuthCrypto.constantTimeEquals(hash1, hashWrongPass), isFalse);
    });

    test(
        'PKCE generator produces RFC 7636 unpadded base64url verifier & S256 challenge',
        () {
      final pkce = AuthCrypto.generatePkcePair();
      expect(pkce.verifier.length, greaterThanOrEqualTo(43));
      expect(pkce.challenge.length, 43);
      expect(pkce.verifier.contains('='), isFalse);
      expect(pkce.challenge.contains('='), isFalse);
    });

    test('validates emails, names, and password strength accurately', () {
      expect(AuthCrypto.validateEmail('user@skift.audio'), isNull);
      expect(AuthCrypto.validateEmail('not-an-email'), isNotNull);
      expect(AuthCrypto.validateFullName('Adam William'), isNull);
      expect(AuthCrypto.validateFullName('A'), isNotNull);
      expect(AuthCrypto.validatePassword('1234567'), isNotNull);
      expect(AuthCrypto.validatePassword('Str0ng!Pass'), isNull);

      final strong = AuthCrypto.evaluatePasswordStrength('Str0ng!Pass2026');
      expect(strong.score, 4);
      expect(strong.label, 'Strong');
    });
  });

  group('SkiftAuthService Email + Password lifecycle', () {
    test(
        'sign up, hydrate across restart, sign out, sign in, and reset password',
        () async {
      final storage = InMemoryAuthStorage();
      final service = _createMockedAuthService(storage: storage);

      final signedUp = await service.signUpWithEmail(
        fullName: 'Adam William',
        email: 'adam@gmail.com',
        password: 'SoundPassword99!',
      );
      expect(signedUp.user.displayName, 'Adam William');
      expect(signedUp.user.initials, 'AW');
      expect(signedUp.user.provider, AuthProviderType.email);

      // Duplicate email must fail (including dot variations & googlemail alias)
      await expectLater(
        service.signUpWithEmail(
          fullName: 'Another User',
          email: 'ADAM@gmail.com',
          password: 'SoundPassword99!',
        ),
        throwsA(isA<SkiftAuthException>()
            .having((e) => e.code, 'code', 'email_already_exists'),),
      );
      await expectLater(
        service.signUpWithEmail(
          fullName: 'Dot Abuser',
          email: 'a.d.a.m@gmail.com',
          password: 'SoundPassword99!',
        ),
        throwsA(isA<SkiftAuthException>()
            .having((e) => e.code, 'code', 'email_already_exists'),),
      );
      await expectLater(
        service.signUpWithEmail(
          fullName: 'Googlemail Abuser',
          email: 'ad.am@googlemail.com',
          password: 'SoundPassword99!',
        ),
        throwsA(isA<SkiftAuthException>()
            .having((e) => e.code, 'code', 'email_already_exists'),),
      );

      // Hydrate into a fresh service instance sharing storage
      final secondInstance = _createMockedAuthService(storage: storage);
      final hydrated = await secondInstance.hydrateSession();
      expect(hydrated?.user.email, 'adam@gmail.com');

      // Sign out clears persisted session
      await secondInstance.signOut();
      expect(await secondInstance.hydrateSession(), isNull);

      // Wrong password rejected
      await expectLater(
        secondInstance.signInWithEmail(
          email: 'adam@gmail.com',
          password: 'WrongPassword!',
        ),
        throwsA(isA<SkiftAuthException>()
            .having((e) => e.code, 'code', 'invalid_credentials'),),
      );

      // Reset password and verify sign-in with new password
      await secondInstance.resetLocalPassword(
        email: 'adam@gmail.com',
        newPassword: 'NewAudioPassword!42',
      );
      final signedIn = await secondInstance.signInWithEmail(
        email: 'adam@gmail.com',
        password: 'NewAudioPassword!42',
      );
      expect(signedIn.user.displayName, 'Adam William');
    });

    test(
        'sign-up email policy blocks + aliases, temp-mail domains, malformed dots, and canonicalizes dot variants',
        () async {
      // Plus trick blocked on Gmail, Outlook, Hotmail
      expect(AuthCrypto.validateSignUpEmail('user+1@gmail.com'), isNotNull);
      expect(AuthCrypto.validateSignUpEmail('user+spam@outlook.com'), isNotNull);
      expect(AuthCrypto.validateSignUpEmail('user+test@hotmail.com'), isNotNull);

      // Malformed dot placement blocked
      expect(AuthCrypto.validateSignUpEmail('.user@gmail.com'), isNotNull);
      expect(AuthCrypto.validateSignUpEmail('user.@gmail.com'), isNotNull);
      expect(AuthCrypto.validateSignUpEmail('us..er@gmail.com'), isNotNull);

      // Non-whitelisted / temp-mail domains blocked
      expect(AuthCrypto.validateSignUpEmail('temp@mailinator.com'), isNotNull);
      expect(AuthCrypto.validateSignUpEmail('temp@guerrillamail.com'), isNotNull);
      expect(AuthCrypto.validateSignUpEmail('temp@10minutemail.com'), isNotNull);
      expect(AuthCrypto.validateSignUpEmail('temp@randomdomain.xyz'), isNotNull);

      // Popular whitelisted domains allowed
      expect(AuthCrypto.validateSignUpEmail('alex@gmail.com'), isNull);
      expect(AuthCrypto.validateSignUpEmail('alex@outlook.com'), isNull);
      expect(AuthCrypto.validateSignUpEmail('alex@hotmail.com'), isNull);
      expect(AuthCrypto.validateSignUpEmail('alex@live.com'), isNull);
      expect(AuthCrypto.validateSignUpEmail('alex@yahoo.com'), isNull);
      expect(AuthCrypto.validateSignUpEmail('alex@icloud.com'), isNull);
      expect(AuthCrypto.validateSignUpEmail('alex@proton.me'), isNull);

      // Canonicalization collapses dot variations & googlemail into 1 identity
      expect(
        AuthCrypto.canonicalizeEmail('j.o.h.n.doe@gmail.com'),
        'johndoe@gmail.com',
      );
      expect(
        AuthCrypto.canonicalizeEmail('john.doe@googlemail.com'),
        'johndoe@gmail.com',
      );
      expect(
        AuthCrypto.canonicalizeEmail('john.doe@outlook.com'),
        'johndoe@outlook.com',
      );

      // Service rejects + and temp-mail on signUpWithEmail
      final service = _createMockedAuthService();
      await expectLater(
        service.signUpWithEmail(
          fullName: 'Plus User',
          email: 'plus+1@outlook.com',
          password: 'SoundPassword99!',
        ),
        throwsA(isA<SkiftAuthException>()
            .having((e) => e.code, 'code', 'invalid_email'),),
      );
      await expectLater(
        service.signUpWithEmail(
          fullName: 'Temp User',
          email: 'burner@mailinator.com',
          password: 'SoundPassword99!',
        ),
        throwsA(isA<SkiftAuthException>()
            .having((e) => e.code, 'code', 'invalid_email'),),
      );
    });
  });

  group('SocialOAuthService Google, Facebook, and Spotify flows', () {
    test('authenticates with Google using PKCE S256 and fetches OIDC profile',
        () async {
      final uris = <Uri>[];
      final service = _createMockedAuthService(capturedAuthUris: uris);

      final session = await service.signInWithSocial(AuthProviderType.google);
      expect(session.user.provider, AuthProviderType.google);
      expect(session.user.displayName, 'Adam William');
      expect(session.user.email, 'adam.william@gmail.com');
      expect(session.user.isVerified, isTrue);

      expect(uris.single.host, 'accounts.google.com');
      expect(uris.single.queryParameters['code_challenge_method'], 'S256');
      expect(uris.single.queryParameters['scope'], contains('email'));
    });

    test('authenticates with Facebook and fetches Graph API profile', () async {
      final uris = <Uri>[];
      final service = _createMockedAuthService(capturedAuthUris: uris);

      final session = await service.signInWithSocial(AuthProviderType.facebook);
      expect(session.user.provider, AuthProviderType.facebook);
      expect(session.user.displayName, 'Maya Rivera');
      expect(session.user.email, 'maya.rivera@example.com');
      expect(uris.single.host, 'www.facebook.com');
      expect(uris.single.queryParameters['response_type'], 'token');
    });

    test(
        'authenticates with Spotify using PKCE S256 and fetches /v1/me profile',
        () async {
      final uris = <Uri>[];
      final service = _createMockedAuthService(capturedAuthUris: uris);

      final session = await service.signInWithSocial(AuthProviderType.spotify);
      expect(session.user.provider, AuthProviderType.spotify);
      expect(session.user.displayName, 'DJ Skift');
      expect(session.user.email, 'dj.skift@spotify.example');
      expect(uris.single.host, 'accounts.spotify.com');
      expect(uris.single.queryParameters['code_challenge_method'], 'S256');
      expect(uris.single.queryParameters['scope'], contains('user-read-email'));
    });

    test('rejects OAuth callback with tampered CSRF state', () async {
      final service = _createMockedAuthService(tamperState: true);
      await expectLater(
        service.signInWithSocial(AuthProviderType.spotify),
        throwsA(isA<SkiftAuthException>()
            .having((e) => e.code, 'code', 'state_mismatch'),),
      );
    });
  });

  group('AuthScreen & ProfileMenuSheet widget flows', () {
    testWidgets(
      'Email Sign Up updates ProfileMenuSheet and Sign Out restores Guest Listener',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockService = _createMockedAuthService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(mockService),
              authProvider.overrideWith(
                (ref) => AuthController(mockService, autoHydrate: false),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const ProfileMenuSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Guest Listener'), findsOneWidget);
        expect(find.byKey(const Key('profile_sign_up_button')), findsOneWidget);

        // Open AuthScreen in Sign Up mode (continuous motion hero runs live)
        await tester.tap(find.byKey(const Key('profile_sign_up_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const Key('auth_screen')), findsOneWidget);
        expect(find.byKey(const Key('auth_first_name_field')), findsOneWidget);
        expect(find.byKey(const Key('auth_last_name_field')), findsOneWidget);
        expect(find.text('your@skift.app'), findsOneWidget);
        expect(find.byKey(const Key('auth_provider_google')), findsOneWidget);
        expect(find.byKey(const Key('auth_provider_facebook')), findsOneWidget);
        expect(find.byKey(const Key('auth_provider_spotify')), findsOneWidget);

        // Verify First name and Last name sit side-by-side on the same row
        final firstRect =
            tester.getRect(find.byKey(const Key('auth_first_name_field')));
        final lastRect =
            tester.getRect(find.byKey(const Key('auth_last_name_field')));
        expect((firstRect.top - lastRect.top).abs(), lessThan(1.0));
        expect(lastRect.left, greaterThan(firstRect.right));

        // Fill out Sign Up form
        await tester.enterText(
          find.byKey(const Key('auth_first_name_field')),
          'Alex',
        );
        await tester.enterText(
          find.byKey(const Key('auth_last_name_field')),
          'Nova',
        );
        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'alex.nova@gmail.com',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'NovaBass!2026',
        );
        await tester.enterText(
          find.byKey(const Key('auth_confirm_password_field')),
          'NovaBass!2026',
        );
        await tester.pump();

        // Submit Sign Up -> prompts post-registration 10-character avatar picker
        await tester.ensureVisible(
          find.byKey(const Key('auth_primary_submit_button')),
        );
        await tester.tap(find.byKey(const Key('auth_primary_submit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(
          find.byKey(const Key('profile_avatar_picker_sheet')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('avatar_picker_photo_option')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(const Key('avatar_picker_option_02_disco_blob')),
        );
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.byKey(const Key('avatar_picker_confirm_button')));
        await tester.pumpAndSettle();

        // Back on ProfileMenuSheet showing real signed-in user with CLOUD badge
        expect(find.byKey(const Key('profile_menu_sheet')), findsOneWidget);
        expect(find.text('Alex Nova'), findsOneWidget);
        expect(find.text('alex.nova@gmail.com'), findsOneWidget);
        expect(find.text('CLOUD'), findsOneWidget);
        expect(
          find.byKey(const Key('profile_account_settings_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('profile_quick_qr_button')),
          findsOneWidget,
        );

        // Open Account Settings and sign out back to Guest Listener
        await tester.tap(
          find.byKey(const Key('profile_account_settings_button')),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('account_sign_out_button')),
          300,
          scrollable: find.descendant(
            of: find.byKey(const Key('account_settings_scroll_view')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account_sign_out_button')));
        await tester.pumpAndSettle();
        expect(find.text('Guest Listener'), findsOneWidget);
        expect(find.byKey(const Key('profile_sign_in_button')), findsOneWidget);
      },
    );

    testWidgets(
      'Google, Facebook, and Spotify buttons sign in cleanly inside AuthScreen',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final entry in [
          (const Key('auth_provider_google'), 'Adam William', 'GOOGLE'),
          (const Key('auth_provider_facebook'), 'Maya Rivera', 'FACEBOOK'),
          (const Key('auth_provider_spotify'), 'DJ Skift', 'SPOTIFY'),
        ]) {
          final mockService = _createMockedAuthService();
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<String>('provider_scope_${entry.$3}'),
              overrides: [
                authServiceProvider.overrideWithValue(mockService),
                authProvider.overrideWith(
                  (ref) => AuthController(mockService, autoHydrate: false),
                ),
                spotifySyncServiceProvider.overrideWithValue(
                  SpotifyPlaylistSyncService(
                    dio: Dio()
                      ..httpClientAdapter = _MockDioAdapter(
                        (_) => const <String, dynamic>{
                          'items': <dynamic>[],
                          'next': null,
                        },
                      ),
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

          await tester.tap(find.byKey(const Key('profile_sign_in_button')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));

          await tester.ensureVisible(find.byKey(entry.$1));
          await tester.tap(find.byKey(entry.$1));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await tester.pump(const Duration(milliseconds: 500));
          expect(
            find.byKey(const Key('profile_avatar_picker_sheet')),
            findsOneWidget,
          );
          await tester.tap(
            find.byKey(const Key('avatar_picker_option_02_disco_blob')),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await tester.pump(const Duration(milliseconds: 500));
          await tester.tap(
            find.byKey(const Key('avatar_picker_confirm_button')),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(
            find.byKey(const Key('spotify_linking_unavailable_dialog')),
            findsNothing,
          );
          expect(find.text(entry.$2), findsOneWidget);
          expect(find.text(entry.$3), findsNothing);
          final icon = tester.widget<SocialProfileIcon>(
            find.byKey(const Key('profile_account_badge')),
          );
          expect(icon.provider.id.toUpperCase(), entry.$3);
          expect(
            (await mockService.hydrateSession())?.user.avatarUrl,
            'larrbi-avatar://02_disco_blob',
          );
        }
      },
    );

    testWidgets(
      'AuthScreen switches between Sign In and Sign Up and renders cleanly across dark/light themes',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final theme in [SkiftTheme.dark(), SkiftTheme.light()]) {
          final mockService = _createMockedAuthService();
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<Brightness>(theme.brightness),
              overrides: [
                authServiceProvider.overrideWithValue(mockService),
                authProvider.overrideWith(
                  (ref) => AuthController(mockService, autoHydrate: false),
                ),
                spotifySyncServiceProvider.overrideWithValue(
                  SpotifyPlaylistSyncService(
                    dio: Dio()
                      ..httpClientAdapter = _MockDioAdapter(
                        (_) => const <String, dynamic>{
                          'items': <dynamic>[],
                          'next': null,
                        },
                      ),
                  ),
                ),
              ],
              child: MaterialApp(
                theme: theme,
                home: const AuthScreen(initialMode: AuthMode.signIn),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(tester.takeException(), isNull);
          expect(
              find.byKey(const Key('auth_header_brand_logo')), findsOneWidget,);
          expect(find.text('SKIFT ID'), findsNothing);
          expect(find.text('your@skift.app'), findsOneWidget);
          expect(find.text('Sign in to Skift'), findsOneWidget);
          expect(find.byKey(const Key('auth_first_name_field')), findsNothing);
          expect(find.byKey(const Key('auth_last_name_field')), findsNothing);

          // Verify refined studio button geometry (no circle shapes)
          final primaryRect = tester.getRect(
            find.byKey(const Key('auth_primary_submit_button')),
          );
          expect(primaryRect.height, equals(46.0));
          expect(primaryRect.bottom, lessThan(760.0));

          final googleRect = tester.getRect(
            find.byKey(const Key('auth_provider_google')),
          );
          final facebookRect = tester.getRect(
            find.byKey(const Key('auth_provider_facebook')),
          );
          final spotifyRect = tester.getRect(
            find.byKey(const Key('auth_provider_spotify')),
          );
          expect(googleRect.height, equals(42.0));
          expect((googleRect.top - facebookRect.top).abs(), lessThan(1.0));
          expect((facebookRect.top - spotifyRect.top).abs(), lessThan(1.0));

          // Ensure zero CircleBorder controls exist anywhere inside AuthScreen
          final circleMaterials = tester
              .widgetList<Material>(
                find.descendant(
                  of: find.byKey(const Key('auth_screen')),
                  matching: find.byType(Material),
                ),
              )
              .where((m) => m.shape is CircleBorder);
          expect(circleMaterials, isEmpty);

          await tester.tap(find.byKey(const Key('auth_tab_sign_up')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(tester.takeException(), isNull);
          expect(find.text('Create your Skift account'), findsOneWidget);
          expect(
              find.byKey(const Key('auth_first_name_field')), findsOneWidget,);
          expect(find.byKey(const Key('auth_last_name_field')), findsOneWidget);

          // Even in Sign Up mode on a compact 360x740 screen, primary CTA fits in viewport
          final signUpCtaRect = tester.getRect(
            find.byKey(const Key('auth_primary_submit_button')),
          );
          expect(signUpCtaRect.bottom, lessThan(740.0));
        }
      },
    );

    testWidgets(
      'Compact Forgot Password sub-dialog operates cleanly and OAuth redirect URI button is removed',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockService = _createMockedAuthService();
        await mockService.signUpWithEmail(
          fullName: 'Lina Echo',
          email: 'lina@hotmail.com',
          password: 'OldPassword!1',
        );
        await mockService.signOut();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(mockService),
              authProvider.overrideWith(
                (ref) => AuthController(mockService, autoHydrate: false),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const AuthScreen(initialMode: AuthMode.signIn),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        // OAuth redirect URI button & dialog are no longer exposed on AuthScreen
        expect(find.byKey(const Key('auth_oauth_info_button')), findsNothing);
        expect(find.text('OAuth 2.0 Redirect URIs'), findsNothing);

        // Open Forgot password sub-dialog and update password
        await tester.tap(find.byKey(const Key('auth_forgot_password_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Reset password'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('reset_email_field')),
          'lina@hotmail.com',
        );
        await tester.enterText(
          find.byKey(const Key('reset_password_field')),
          'NewPassword!2026',
        );
        await tester.tap(find.byKey(const Key('reset_submit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Reset password'), findsNothing);
        expect(find.byKey(const Key('auth_info_banner')), findsOneWidget);
      },
    );

    testWidgets(
      'AuthScreen adapts cleanly to Minimal Dark and Minimal Light themes with zero lilac accents',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final entry in [
          (SkiftTheme.dark(minimal: true), SkiftThemeTokens.darkMinimal),
          (SkiftTheme.light(minimal: true), SkiftThemeTokens.lightMinimal),
        ]) {
          final mockService = _createMockedAuthService();
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<String>('minimal_${entry.$1.brightness}'),
              overrides: [
                authServiceProvider.overrideWithValue(mockService),
                authProvider.overrideWith(
                  (ref) => AuthController(mockService, autoHydrate: false),
                ),
                spotifySyncServiceProvider.overrideWithValue(
                  SpotifyPlaylistSyncService(
                    dio: Dio()
                      ..httpClientAdapter = _MockDioAdapter(
                        (_) => const <String, dynamic>{
                          'items': <dynamic>[],
                          'next': null,
                        },
                      ),
                  ),
                ),
              ],
              child: MaterialApp(
                theme: entry.$1,
                home: const AuthScreen(initialMode: AuthMode.signIn),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 450));

          expect(tester.takeException(), isNull);

          // Full-page Scaffold canvas uses exact monochrome minimal token
          final scaffold = tester.widget<Scaffold>(
            find.byKey(const Key('auth_screen')),
          );
          expect(scaffold.backgroundColor, equals(entry.$2.canvas));

          // Brand wordmark is explicitly excluded from minimal theme filtering
          final logoAncestors = find.ancestor(
            of: find.byKey(const Key('auth_header_brand_logo')),
            matching: find.byType(ColorFiltered),
          );
          expect(logoAncestors, findsNothing);

          // Resolved palette is monochrome with zero purple/lilac accent
          final palette = AuthSurfacePalette.fromFlags(
            isDark: entry.$1.brightness == Brightness.dark,
            isMinimal: true,
          );
          expect(palette.isMinimal, isTrue);
          expect(palette.accent, equals(entry.$2.accent));
          expect(palette.accent, isNot(equals(SkiftPalette.wordmarkLilac)));
          expect(
            palette.accent,
            isNot(equals(SkiftPalette.orchidMagentaDark)),
          );
        }
      },
    );

    testWidgets(
      'Full-section AuthScreen renders latest intro slides, split desktop layout, and honors reduceMotion',
      (WidgetTester tester) async {
        // 1. Mobile full-section latest intro content showcase
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mockService = _createMockedAuthService();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(mockService),
              authProvider.overrideWith(
                (ref) => AuthController(mockService, autoHydrate: false),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(minimal: true),
              home: const AuthScreen(initialMode: AuthMode.signIn),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('auth_motion_hero_stage')), findsOneWidget);
        expect(find.byKey(const Key('auth_intro_artwork_0')), findsOneWidget);
        expect(find.bySemanticsLabel('Hear your music.'), findsOneWidget);
        final descText = tester.widget<Text>(
          find.text(
            'Your library, YouTube Music, and SoundCloud in one place.',
          ),
        );
        expect(descText.style?.letterSpacing, greaterThanOrEqualTo(0.0));
        expect(find.text('Hear Your Sound'), findsNothing);
        expect(find.text('Pick your'), findsNothing);
        expect(find.text('style.'), findsNothing);
        expect(find.text('PKCE · SHA-256'), findsNothing);
        expect(find.byKey(const Key('auth_footer_switch_mode')), findsOneWidget);

        // Tap slide 2 (Find new favorites.) & slide 3 (Shape your sound.)
        await tester.tap(find.byKey(const Key('auth_hero_chapter_1')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byKey(const Key('auth_intro_artwork_1')), findsOneWidget);
        expect(find.bySemanticsLabel('Find new favorites.'), findsOneWidget);

        await tester.tap(find.byKey(const Key('auth_hero_chapter_2')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byKey(const Key('auth_intro_artwork_2')), findsOneWidget);
        expect(find.bySemanticsLabel('Shape your sound.'), findsOneWidget);
        expect(find.byKey(const Key('auth_hero_chapter_3')), findsNothing);

        // 2. Wide tablet/desktop split-pane studio layout
        tester.view.physicalSize = const Size(1024, 768);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);

        final heroRect = tester.getRect(
          find.byKey(const Key('auth_motion_hero_stage')),
        );
        final ctaRect = tester.getRect(
          find.byKey(const Key('auth_primary_submit_button')),
        );
        expect(heroRect.width, greaterThan(420.0));
        expect(ctaRect.left, greaterThan(heroRect.right));

        // 3. Reduce Motion settles cleanly with pumpAndSettle (zero infinite ticker)
        SharedPreferences.setMockInitialValues(<String, Object>{
          'skift_reduce_motion_v1': true,
        });
        final container = ProviderContainer(
          overrides: [
            authServiceProvider.overrideWithValue(mockService),
            authProvider.overrideWith(
              (ref) => AuthController(mockService, autoHydrate: false),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(appSettingsProvider.notifier).setReduceMotion(true);

        tester.view.physicalSize = const Size(393, 852);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              key: const ValueKey<String>('reduce_motion_app'),
              theme: SkiftTheme.light(minimal: true),
              home: const AuthScreen(initialMode: AuthMode.signIn),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('auth_motion_hero_stage')), findsOneWidget);

        // 4. Short phone landscape zero-overflow check (Sign In & Sign Up)
        for (final mode in const [AuthMode.signIn, AuthMode.signUp]) {
          for (final size in const [
            Size(640, 360),
            Size(844, 390),
            Size(915, 412),
          ]) {
            tester.view.physicalSize = size;
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: MaterialApp(
                  key: ValueKey<String>('landscape_${mode.name}_${size.width}'),
                  theme: SkiftTheme.dark(minimal: true),
                  home: AuthScreen(initialMode: mode),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(
              find.byKey(const Key('auth_motion_hero_stage')),
              findsOneWidget,
            );
          }
        }
      },
    );

    test(
      'SkiftAuthService uses SpotifyWebSessionService on Android, refreshes token, and clears session on sign out',
      () async {
        final fakeWebSession = _FakeSpotifyWebSessionService();
        final storage = InMemoryAuthStorage();
        final authService = SkiftAuthService(
          storage: storage,
          spotifyWebSession: fakeWebSession,
        );

        final session =
            await authService.signInWithSocial(AuthProviderType.spotify);
        expect(session.user.provider, AuthProviderType.spotify);
        expect(session.user.displayName, 'Alex Beats');
        expect(session.user.email, 'alex.beats@spotify.example');
        expect(session.user.avatarUrl, 'https://i.scdn.co/image/alex');
        expect(
          session.refreshToken,
          SpotifyWebSessionService.webSessionRefreshMarker,
        );
        expect(session.accessToken, 'web_bearer_initial');

        // Refreshing the web-session token mints a new bearer via sp_dc
        final refreshed = await authService.ensureValidSpotifySession(
          session,
          forceRefresh: true,
        );
        expect(refreshed?.accessToken, 'web_bearer_refreshed');

        // Signing out clears the stored Spotify WebView session too
        await authService.signOut();
        expect(fakeWebSession.clearCalls, 1);
        expect(await authService.hydrateSession(), isNull);
      },
    );
  });
}

class _FakeSpotifyWebSessionService extends SpotifyWebSessionService {
  int clearCalls = 0;
  bool _hasSession = false;

  @override
  bool get isSupportedPlatform => true;

  @override
  Future<bool> hasStoredSession() async => _hasSession;

  @override
  Future<String?> signInWithWebView() async {
    _hasSession = true;
    return 'fake_sp_dc_cookie_123';
  }

  @override
  Future<SpotifyWebProfile> fetchCurrentUserProfile({
    bool forceTokenRefresh = false,
  }) async {
    return SpotifyWebProfile(
      id: 'alex_beats_99',
      displayName: 'Alex Beats',
      email: 'alex.beats@spotify.example',
      avatarUrl: 'https://i.scdn.co/image/alex',
      accessToken: 'web_bearer_initial',
      expiresAtMs:
          DateTime.now().toUtc().add(const Duration(hours: 1)).millisecondsSinceEpoch,
      spDc: 'fake_sp_dc_cookie_123',
    );
  }

  @override
  Future<({String accessToken, int expiresAtMs})> refreshAccessToken({
    bool force = false,
  }) async {
    return (
      accessToken: 'web_bearer_refreshed',
      expiresAtMs:
          DateTime.now().toUtc().add(const Duration(hours: 1)).millisecondsSinceEpoch,
    );
  }

  @override
  Future<void> clearSession() async {
    clearCalls++;
    _hasSession = false;
  }
}
