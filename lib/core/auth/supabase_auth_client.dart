import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/profile_avatars.dart';
import 'auth_models.dart';

/// Outcome of a Supabase email/password sign-up request.
///
/// When Supabase email verification is enabled (`mailer_autoconfirm: false`),
/// [session] is null and [requiresEmailConfirmation] is true until the user
/// clicks the verification link sent via Resend (`noreply@larrbi.app`).
class SupabaseSignUpResult {
  const SupabaseSignUpResult({
    required this.email,
    this.session,
    this.requiresEmailConfirmation = false,
  });

  final String email;
  final AuthSession? session;
  final bool requiresEmailConfirmation;
}

/// Outcome of a Supabase email-change request (`PUT /auth/v1/user`).
class SupabaseEmailUpdateResult {
  const SupabaseEmailUpdateResult({
    required this.session,
    required this.requestedEmail,
    this.requiresConfirmation = false,
  });

  final AuthSession session;
  final String requestedEmail;
  final bool requiresConfirmation;
}

/// Lightweight, strongly-typed Supabase GoTrue (`/auth/v1`) and Profiles
/// (`/rest/v1/profiles`) HTTP client built on top of `Dio`.
///
/// Modern `sb_publishable_` keys are NOT JWTs:
/// - Every request sends `apikey: <publishableKey>`.
/// - `Authorization: Bearer <userJwt>` is sent ONLY when a user JWT exists,
///   never with `sb_publishable_` as the bearer token.
class SkiftSupabaseAuthClient {
  SkiftSupabaseAuthClient({
    required SkiftAppConfig config,
    Dio? dio,
  })  : _config = config,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                headers: const <String, dynamic>{
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            );

  final SkiftAppConfig _config;
  final Dio _dio;

  bool get isConfigured => _config.isSupabaseConfigured;
  bool get hasAuthBridge => _config.isAuthBridgeConfigured;
  String get authBridgeUrl => _config.authBridgeUrl.trim();
  String get supabaseUrl => _config.supabaseUrl;
  String get publishableKey => _config.supabasePublishableKey;
  String get authCallbackUrl => _config.authCallbackUrl;
  String get passwordResetRedirectUrl => _config.passwordResetRedirectUrl;

  Map<String, dynamic> _headers({String? accessToken}) {
    final token = (accessToken ?? '').trim();
    return <String, dynamic>{
      'apikey': publishableKey,
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Checks the server-side email policy RPC (`check_signup_email_policy`) before
  /// calling `/auth/v1/signup` or `/auth/v1/user` so users receive a clear,
  /// professional message instead of GoTrue's generic trigger wrapper.
  Future<void> _precheckEmailPolicy(String email) async {
    try {
      final response = await _dio.post<dynamic>(
        '$supabaseUrl/rest/v1/rpc/check_signup_email_policy',
        data: <String, dynamic>{'p_email': email.trim().toLowerCase()},
        options: Options(headers: _headers()),
      );
      final payload = _asMap(response.data);
      if (payload.isNotEmpty && payload['ok'] == false) {
        final code = (payload['code'] ?? 'invalid_email').toString().trim();
        final msg = (payload['message'] ?? '').toString().trim();
        throw SkiftAuthException(
          msg.isNotEmpty
              ? msg
              : 'This email address is not eligible for registration.',
          code: code.isNotEmpty ? code : 'invalid_email',
        );
      }
    } on SkiftAuthException {
      rethrow;
    } catch (_) {
      // Non-fatal if RPC is not yet deployed; the auth.users trigger still enforces policy.
    }
  }

  /// Registers a new cloud Skift account in Supabase Auth.
  Future<SupabaseSignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String firstName,
    required String lastName,
  }) async {
    _ensureConfigured();
    await _precheckEmailPolicy(email);
    try {
      final response = await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/signup',
        queryParameters: <String, dynamic>{
          'redirect_to': authCallbackUrl,
        },
        data: <String, dynamic>{
          'email': email,
          'password': password,
          'data': <String, dynamic>{
            'full_name': fullName,
            'display_name': fullName,
            'first_name': firstName,
            'last_name': lastName,
          },
        },
        options: Options(headers: _headers()),
      );

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload);
      final accessToken = (payload['access_token'] ?? '').toString().trim();

      // Supabase returns an empty `identities` array with no session when an
      // account already exists (anti-enumeration mode).
      if (accessToken.isEmpty && userMap != null) {
        final identities = userMap['identities'];
        if (identities is List && identities.isEmpty) {
          throw const SkiftAuthException(
            'An account with this email already exists. Switch to Sign In instead.',
            code: 'email_already_exists',
          );
        }
        return SupabaseSignUpResult(
          email: email,
          requiresEmailConfirmation: true,
        );
      }

      if (accessToken.isEmpty || userMap == null) {
        return SupabaseSignUpResult(
          email: email,
          requiresEmailConfirmation: true,
        );
      }

      final session = _buildSession(
        payload: payload,
        userMap: userMap,
        fallbackFirstName: firstName,
        fallbackLastName: lastName,
        fallbackFullName: fullName,
      );
      return SupabaseSignUpResult(
        email: session.user.email,
        session: session,
      );
    } on DioException catch (e) {
      throw _mapDioError(e, fallbackMessage: 'Could not create Skift account.');
    }
  }

  /// Signs in an existing cloud Skift account using email + password.
  Future<AuthSession> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _ensureConfigured();
    try {
      final response = await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/token',
        queryParameters: const <String, dynamic>{
          'grant_type': 'password',
        },
        data: <String, dynamic>{
          'email': email,
          'password': password,
        },
        options: Options(headers: _headers()),
      );

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload);
      final accessToken = (payload['access_token'] ?? '').toString().trim();
      if (accessToken.isEmpty || userMap == null) {
        throw const SkiftAuthException(
          'Supabase did not return a valid user session.',
          code: 'invalid_session_response',
        );
      }

      return _buildSession(payload: payload, userMap: userMap);
    } on DioException catch (e) {
      throw _mapDioError(e, fallbackMessage: 'Sign-in failed. Please try again.');
    }
  }

  /// Exchanges an OIDC ID token (e.g. from Google Sign-In) for a full Supabase
  /// Cloud session so OAuth users get unified cloud library & credit sync.
  Future<AuthSession> signInWithIdToken({
    required AuthProviderType provider,
    required String idToken,
    String? accessToken,
    SkiftUser? fallbackUser,
  }) async {
    _ensureConfigured();
    try {
      final response = await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/token',
        queryParameters: const <String, dynamic>{
          'grant_type': 'id_token',
        },
        data: <String, dynamic>{
          'provider': provider.id,
          'id_token': idToken.trim(),
          if ((accessToken ?? '').trim().isNotEmpty)
            'access_token': accessToken!.trim(),
        },
        options: Options(headers: _headers()),
      );

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload);
      final token = (payload['access_token'] ?? '').toString().trim();
      if (token.isEmpty || userMap == null) {
        throw const SkiftAuthException(
          'Supabase did not return a valid cloud session for OAuth login.',
          code: 'invalid_session_response',
        );
      }

      return _buildSession(
        payload: payload,
        userMap: userMap,
        fallbackFirstName: fallbackUser?.firstName,
        fallbackLastName: fallbackUser?.lastName,
        fallbackFullName: fallbackUser?.displayName,
        fallbackUser: fallbackUser,
        providerOverride: provider,
      );
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage: 'Could not link ${provider.displayName} with Skift Cloud.',
      );
    }
  }

  /// Builds the Supabase GoTrue OAuth 2.0 PKCE authorization URL
  /// (`GET /auth/v1/authorize`) so the OAuth provider (e.g. Facebook) redirects
  /// through Supabase's HTTPS callback (`.../auth/v1/callback`) and back to the
  /// app's [redirectTo] URI with a PKCE `code`.
  Uri buildOAuthAuthorizeUri({
    required AuthProviderType provider,
    required String redirectTo,
    required String codeChallenge,
    String? scopes,
  }) {
    _ensureConfigured();
    final base = Uri.parse('$supabaseUrl/auth/v1/authorize');
    final cleanScopes = (scopes ?? '').trim();
    return base.replace(
      queryParameters: <String, String>{
        'provider': provider.id,
        'redirect_to': redirectTo.trim(),
        'code_challenge': codeChallenge.trim(),
        'code_challenge_method': 's256',
        if (cleanScopes.isNotEmpty) 'scopes': cleanScopes,
      },
    );
  }

  /// Exchanges a Supabase OAuth PKCE authorization `code` + `code_verifier` at
  /// `POST /auth/v1/token?grant_type=pkce` for a full Supabase Cloud session.
  Future<AuthSession> exchangePkceCode({
    required AuthProviderType provider,
    required String authCode,
    required String codeVerifier,
  }) async {
    _ensureConfigured();
    final cleanCode = authCode.trim();
    final cleanVerifier = codeVerifier.trim();
    if (cleanCode.isEmpty || cleanVerifier.isEmpty) {
      throw SkiftAuthException(
        'Missing ${provider.displayName} PKCE verification parameters.',
        code: 'missing_pkce_params',
      );
    }
    try {
      final response = await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/token',
        queryParameters: const <String, dynamic>{
          'grant_type': 'pkce',
        },
        data: <String, dynamic>{
          'auth_code': cleanCode,
          'code_verifier': cleanVerifier,
        },
        options: Options(headers: _headers()),
      );

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload);
      final token = (payload['access_token'] ?? '').toString().trim();
      if (token.isEmpty || userMap == null) {
        throw SkiftAuthException(
          'Supabase did not return a valid cloud session for ${provider.displayName} login.',
          code: 'invalid_session_response',
        );
      }

      return _buildSession(
        payload: payload,
        userMap: userMap,
        providerOverride: provider,
      );
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage:
            'Could not complete ${provider.displayName} sign-in with Skift Cloud.',
      );
    }
  }

  /// Verifies a one-time Supabase `token_hash` minted server-side by the
  /// `auth.skiftmusic.cv` Cloudflare Worker bridge (`POST /auth/v1/verify`) and
  /// returns a full Supabase Cloud session (`cloudSynced`).
  Future<AuthSession> verifyTokenHash({
    required AuthProviderType provider,
    required String tokenHash,
    String verifyType = 'magiclink',
    String? fallbackFullName,
    String? fallbackAvatarUrl,
  }) async {
    _ensureConfigured();
    final cleanHash = tokenHash.trim();
    if (cleanHash.isEmpty) {
      throw SkiftAuthException(
        'Missing ${provider.displayName} verification token.',
        code: 'missing_token_hash',
      );
    }

    final candidateTypes = <String>{
      verifyType.trim().isNotEmpty ? verifyType.trim() : 'magiclink',
      'magiclink',
      'signup',
      'email',
    }.toList();

    DioException? lastError;
    for (final candidate in candidateTypes) {
      try {
        final response = await _dio.post<dynamic>(
          '$supabaseUrl/auth/v1/verify',
          data: <String, dynamic>{
            'type': candidate,
            'token_hash': cleanHash,
          },
          options: Options(headers: _headers()),
        );

        final payload = _asMap(response.data);
        final userMap = _extractUserMap(payload);
        final token = (payload['access_token'] ?? '').toString().trim();
        if (token.isEmpty || userMap == null) {
          throw SkiftAuthException(
            'Supabase did not return a valid cloud session for ${provider.displayName} login.',
            code: 'invalid_session_response',
          );
        }

        final fallbackUser = (fallbackAvatarUrl ?? '').trim().isNotEmpty
            ? SkiftUser(
                id: '',
                displayName: (fallbackFullName ?? '').trim(),
                firstName: '',
                lastName: '',
                email: '',
                avatarUrl: fallbackAvatarUrl!.trim(),
                provider: provider,
                isVerified: true,
                createdAt: DateTime.now().toUtc(),
                lastLoginAt: DateTime.now().toUtc(),
                syncMode: AccountSyncMode.cloudSynced,
              )
            : null;

        return _buildSession(
          payload: payload,
          userMap: userMap,
          fallbackFullName: fallbackFullName,
          fallbackUser: fallbackUser,
          providerOverride: provider,
        );
      } on DioException catch (e) {
        lastError = e;
        final status = e.response?.statusCode ?? 0;
        if (status != 401 && status != 403 && status != 400) {
          rethrow;
        }
      }
    }

    throw _mapDioError(
      lastError!,
      fallbackMessage:
          'Could not complete ${provider.displayName} sign-in with Skift Cloud.',
    );
  }

  /// Completes linking a Facebook account to an existing Skift account by
  /// confirming the user's Skift password at `POST <authBridgeUrl>/auth/facebook/link`,
  /// or creates a new account when [createNewAccount] is true.
  Future<AuthSession> completeFacebookAccountLink({
    required PendingFacebookLink pendingLink,
    String? email,
    String password = '',
    bool createNewAccount = false,
  }) async {
    _ensureConfigured();
    if (!hasAuthBridge) {
      throw const SkiftAuthException(
        'Facebook account linking bridge is not configured.',
        code: 'bridge_not_configured',
      );
    }

    final base = authBridgeUrl.replaceAll(RegExp(r'/+$'), '');
    if (createNewAccount) {
      try {
        final response = await _dio.post<dynamic>(
          '$base/auth/facebook/link',
          data: <String, dynamic>{
            'link_token': pendingLink.linkToken,
            'action': 'create_new',
          },
          options: Options(
            headers: const <String, dynamic>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
          ),
        );
        final payload = _asMap(response.data);
        final tokenHash = (payload['token_hash'] ?? '').toString().trim();
        final verifyType = (payload['verify_type'] ?? 'magiclink').toString().trim();
        return await verifyTokenHash(
          provider: AuthProviderType.facebook,
          tokenHash: tokenHash,
          verifyType: verifyType.isNotEmpty ? verifyType : 'magiclink',
          fallbackFullName: pendingLink.displayName,
          fallbackAvatarUrl: pendingLink.avatarUrl,
        );
      } on DioException catch (e) {
        throw _mapDioError(
          e,
          fallbackMessage: 'Could not create your Facebook Skift account.',
        );
      }
    }

    final targetEmail = (email ?? pendingLink.email).trim().toLowerCase();
    if (targetEmail.isEmpty) {
      throw const SkiftAuthException(
        'Please enter your Skift email address.',
        code: 'missing_email',
      );
    }
    if (password.isEmpty) {
      throw const SkiftAuthException(
        'Please enter your Skift password.',
        code: 'missing_password',
      );
    }

    try {
      final response = await _dio.post<dynamic>(
        '$base/auth/facebook/link',
        data: <String, dynamic>{
          'link_token': pendingLink.linkToken,
          'email': targetEmail,
          'password': password,
        },
        options: Options(
          headers: const <String, dynamic>{
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
        ),
      );

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload);
      final token = (payload['access_token'] ?? '').toString().trim();
      if (token.isEmpty || userMap == null) {
        throw const SkiftAuthException(
          'Could not connect Facebook to your Skift account.',
          code: 'invalid_session_response',
        );
      }

      return _buildSession(
        payload: payload,
        userMap: userMap,
        fallbackFullName: pendingLink.displayName,
        providerOverride: AuthProviderType.facebook,
      );
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage: 'Incorrect Skift email or password. Please try again.',
      );
    }
  }

  /// Refreshes an expired Supabase session using its `refresh_token`.
  Future<AuthSession> refreshSession(String refreshToken) async {
    _ensureConfigured();
    final trimmed = refreshToken.trim();
    if (trimmed.isEmpty) {
      throw const SkiftAuthException(
        'Missing refresh token.',
        code: 'missing_refresh_token',
      );
    }
    try {
      final response = await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/token',
        queryParameters: const <String, dynamic>{
          'grant_type': 'refresh_token',
        },
        data: <String, dynamic>{
          'refresh_token': trimmed,
        },
        options: Options(headers: _headers()),
      );

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload);
      final accessToken = (payload['access_token'] ?? '').toString().trim();
      if (accessToken.isEmpty || userMap == null) {
        throw const SkiftAuthException(
          'Session expired. Please sign in again.',
          code: 'session_expired',
        );
      }
      return _buildSession(payload: payload, userMap: userMap);
    } on DioException catch (e) {
      throw _mapDioError(e, fallbackMessage: 'Could not refresh Skift session.');
    }
  }

  /// Requests a password recovery email sent through Resend (`noreply@larrbi.app`)
  /// pointing to `https://larrbi.app/reset-password`.
  Future<void> sendPasswordResetEmail({required String email}) async {
    _ensureConfigured();
    try {
      await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/recover',
        queryParameters: <String, dynamic>{
          'redirect_to': passwordResetRedirectUrl,
        },
        data: <String, dynamic>{
          'email': email,
        },
        options: Options(headers: _headers()),
      );
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage: 'Could not send password reset email.',
      );
    }
  }

  /// Updates the signed-in user's avatar URL in Supabase Auth metadata and
  /// `public.profiles`. Supports both HTTPS URLs (e.g. Google) and bundled
  /// `larrbi-avatar://` character URIs.
  Future<AuthSession> updateAvatarUrl(
    AuthSession current, {
    required String? avatarUrl,
  }) async {
    _ensureConfigured();
    final cleaned = (avatarUrl ?? '').trim();
    try {
      final response = await _dio.put<dynamic>(
        '$supabaseUrl/auth/v1/user',
        data: <String, dynamic>{
          'data': <String, dynamic>{
            'avatar_url': cleaned,
            // Social providers can refresh avatar_url on subsequent sign-ins.
            'larrbi_avatar': SkiftProfileAvatars.fromUri(cleaned)?.uri,
          },
        },
        options: Options(headers: _headers(accessToken: current.accessToken)),
      );

      try {
        await _dio.patch<dynamic>(
          '$supabaseUrl/rest/v1/profiles',
          queryParameters: <String, dynamic>{
            'id': 'eq.${current.user.id}',
          },
          data: <String, dynamic>{
            'avatar_url': cleaned.isEmpty ? null : cleaned,
          },
          options: Options(
            headers: <String, dynamic>{
              ..._headers(accessToken: current.accessToken),
              'Prefer': 'return=minimal',
            },
          ),
        );
      } catch (_) {
        // Non-fatal if profile table hasn't been created yet.
      }

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload) ?? payload;
      final parsed = _parseUser(userMap, fallbackUser: current.user);
      final updatedUser = parsed.copyWith(
        avatarUrl: cleaned.isNotEmpty ? cleaned : null,
        clearAvatarUrl: cleaned.isEmpty,
      );
      return current.copyWith(user: updatedUser);
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage: 'Could not update profile picture.',
      );
    }
  }

  /// Updates the signed-in user's name in Supabase Auth metadata and `public.profiles`.
  Future<AuthSession> updateDisplayName(
    AuthSession current, {
    required String fullName,
    required String firstName,
    required String lastName,
  }) async {
    _ensureConfigured();
    try {
      final response = await _dio.put<dynamic>(
        '$supabaseUrl/auth/v1/user',
        data: <String, dynamic>{
          'data': <String, dynamic>{
            'full_name': fullName,
            'display_name': fullName,
            'first_name': firstName,
            'last_name': lastName,
          },
        },
        options: Options(headers: _headers(accessToken: current.accessToken)),
      );

      // Best-effort sync to public.profiles (trigger handles insert; update keeps table fresh).
      try {
        await _dio.patch<dynamic>(
          '$supabaseUrl/rest/v1/profiles',
          queryParameters: <String, dynamic>{
            'id': 'eq.${current.user.id}',
          },
          data: <String, dynamic>{
            'display_name': fullName,
            'first_name': firstName,
            'last_name': lastName,
          },
          options: Options(
            headers: <String, dynamic>{
              ..._headers(accessToken: current.accessToken),
              'Prefer': 'return=minimal',
            },
          ),
        );
      } catch (_) {
        // Non-fatal if profile table hasn't been created yet.
      }

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload) ?? payload;
      final updatedUser = _parseUser(
        userMap,
        fallbackFirstName: firstName,
        fallbackLastName: lastName,
        fallbackFullName: fullName,
        fallbackUser: current.user,
      );
      return current.copyWith(user: updatedUser);
    } on DioException catch (e) {
      throw _mapDioError(e, fallbackMessage: 'Could not update profile name.');
    }
  }

  /// Fetches the freshest user record from Supabase Auth (`/auth/v1/user`).
  Future<AuthSession> fetchCurrentUser(AuthSession current) async {
    _ensureConfigured();
    try {
      final response = await _dio.get<dynamic>(
        '$supabaseUrl/auth/v1/user',
        options: Options(headers: _headers(accessToken: current.accessToken)),
      );
      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload) ?? payload;
      final updatedUser = _parseUser(userMap, fallbackUser: current.user);
      return current.copyWith(user: updatedUser);
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage: 'Could not refresh cloud account profile.',
      );
    }
  }

  /// Requests an email change on the signed-in Supabase user.
  ///
  /// When email-change confirmation is enabled in Supabase, the account keeps
  /// its current email until the user clicks the confirmation link sent to
  /// [newEmail] (`requiresConfirmation == true`).
  Future<SupabaseEmailUpdateResult> updateEmail(
    AuthSession current, {
    required String newEmail,
  }) async {
    _ensureConfigured();
    final normalized = newEmail.trim().toLowerCase();
    await _precheckEmailPolicy(normalized);
    try {
      final response = await _dio.put<dynamic>(
        '$supabaseUrl/auth/v1/user',
        queryParameters: <String, dynamic>{
          'redirect_to': authCallbackUrl,
        },
        data: <String, dynamic>{
          'email': normalized,
        },
        options: Options(headers: _headers(accessToken: current.accessToken)),
      );

      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload) ?? payload;
      final pendingNewEmail =
          (userMap['new_email'] ?? '').toString().trim().toLowerCase();
      final updatedUser = _parseUser(userMap, fallbackUser: current.user);
      final requiresConfirmation =
          pendingNewEmail.isNotEmpty || updatedUser.email != normalized;

      if (!requiresConfirmation) {
        try {
          await _dio.patch<dynamic>(
            '$supabaseUrl/rest/v1/profiles',
            queryParameters: <String, dynamic>{
              'id': 'eq.${current.user.id}',
            },
            data: <String, dynamic>{
              'email': normalized,
            },
            options: Options(
              headers: <String, dynamic>{
                ..._headers(accessToken: current.accessToken),
                'Prefer': 'return=minimal',
              },
            ),
          );
        } catch (_) {
          // Non-fatal if profiles table is not reachable.
        }
      }

      return SupabaseEmailUpdateResult(
        session: current.copyWith(user: updatedUser),
        requestedEmail: normalized,
        requiresConfirmation: requiresConfirmation,
      );
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage: 'Could not update account email.',
      );
    }
  }

  /// Updates the signed-in Supabase user's password (`PUT /auth/v1/user`).
  Future<AuthSession> updatePassword(
    AuthSession current, {
    required String newPassword,
  }) async {
    _ensureConfigured();
    try {
      final response = await _dio.put<dynamic>(
        '$supabaseUrl/auth/v1/user',
        data: <String, dynamic>{
          'password': newPassword,
        },
        options: Options(headers: _headers(accessToken: current.accessToken)),
      );
      final payload = _asMap(response.data);
      final userMap = _extractUserMap(payload) ?? payload;
      final updatedUser = _parseUser(userMap, fallbackUser: current.user);
      return current.copyWith(user: updatedUser);
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage: 'Could not update password.',
      );
    }
  }

  /// Resends the signup email verification link via Resend (`noreply@larrbi.app`).
  Future<void> resendVerificationEmail({required String email}) async {
    _ensureConfigured();
    try {
      await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/resend',
        queryParameters: <String, dynamic>{
          'redirect_to': authCallbackUrl,
        },
        data: <String, dynamic>{
          'type': 'signup',
          'email': email.trim().toLowerCase(),
        },
        options: Options(headers: _headers()),
      );
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        fallbackMessage: 'Could not resend verification email.',
      );
    }
  }

  /// Revokes Supabase JWT session(s) on the server (best-effort).
  ///
  /// [scope] accepts `'local'`, `'others'`, or `'global'`.
  Future<void> signOut(
    String accessToken, {
    String scope = 'local',
  }) async {
    if (!isConfigured || accessToken.trim().isEmpty) return;
    try {
      await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/logout',
        queryParameters: <String, dynamic>{'scope': scope},
        options: Options(headers: _headers(accessToken: accessToken)),
      );
    } catch (_) {
      // Always allow local sign-out even when offline.
    }
  }

  void _ensureConfigured() {
    if (!isConfigured) {
      throw const SkiftAuthException(
        'Cloud authentication is not configured for this build.',
        code: 'supabase_not_configured',
      );
    }
  }

  AuthSession _buildSession({
    required Map<String, dynamic> payload,
    required Map<String, dynamic> userMap,
    String? fallbackFirstName,
    String? fallbackLastName,
    String? fallbackFullName,
    SkiftUser? fallbackUser,
    AuthProviderType? providerOverride,
  }) {
    final now = DateTime.now().toUtc();
    final accessToken = (payload['access_token'] ?? '').toString().trim();
    final refreshRaw = (payload['refresh_token'] ?? '').toString().trim();
    final expiresInSec = int.tryParse((payload['expires_in'] ?? '').toString());
    final expiresAtEpoch = int.tryParse((payload['expires_at'] ?? '').toString());
    DateTime? expiresAt;
    if (expiresAtEpoch != null && expiresAtEpoch > 0) {
      expiresAt = DateTime.fromMillisecondsSinceEpoch(
        expiresAtEpoch * 1000,
        isUtc: true,
      );
    } else if (expiresInSec != null && expiresInSec > 0) {
      expiresAt = now.add(Duration(seconds: expiresInSec));
    }

    final user = _parseUser(
      userMap,
      fallbackFirstName: fallbackFirstName,
      fallbackLastName: fallbackLastName,
      fallbackFullName: fallbackFullName,
      fallbackUser: fallbackUser,
      providerOverride: providerOverride,
    );

    return AuthSession(
      user: user,
      accessToken: accessToken,
      refreshToken: refreshRaw.isNotEmpty ? refreshRaw : null,
      signedInAt: now,
      expiresAt: expiresAt,
    );
  }

  SkiftUser _parseUser(
    Map<String, dynamic> userMap, {
    String? fallbackFirstName,
    String? fallbackLastName,
    String? fallbackFullName,
    SkiftUser? fallbackUser,
    AuthProviderType? providerOverride,
  }) {
    final id = (userMap['id'] ?? fallbackUser?.id ?? '').toString().trim();
    final email = (userMap['email'] ?? fallbackUser?.email ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final metaRaw = userMap['user_metadata'];
    final meta = metaRaw is Map
        ? Map<String, dynamic>.from(metaRaw)
        : const <String, dynamic>{};

    final metaFirst = (meta['first_name'] ?? fallbackFirstName ?? '')
        .toString()
        .trim();
    final metaLast =
        (meta['last_name'] ?? fallbackLastName ?? '').toString().trim();
    final metaFull = (meta['display_name'] ??
            meta['full_name'] ??
            meta['name'] ??
            fallbackFullName ??
            '')
        .toString()
        .trim();

    final combinedFromParts =
        [metaFirst, metaLast].where((p) => p.isNotEmpty).join(' ').trim();
    final displayName = metaFull.isNotEmpty
        ? metaFull
        : (combinedFromParts.isNotEmpty
            ? combinedFromParts
            : (fallbackUser?.displayName ??
                (email.contains('@') ? email.split('@').first : 'Listener')));
    final nameParts = displayName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final firstName =
        metaFirst.isNotEmpty ? metaFirst : (nameParts.isNotEmpty ? nameParts.first : '');
    final lastName = metaLast.isNotEmpty
        ? metaLast
        : (nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '');

    final metaPicture = meta['picture'] is String ? meta['picture'] : null;
    final avatarRaw =
        (SkiftProfileAvatars.fromUri(meta['larrbi_avatar']?.toString())?.uri ??
                meta['avatar_url'] ??
                metaPicture ??
                fallbackUser?.avatarUrl ??
                '')
            .toString()
            .trim();
    final emailConfirmedAt =
        (userMap['email_confirmed_at'] ?? userMap['confirmed_at'] ?? '')
            .toString()
            .trim();

    final metaProviderRaw = (meta['auth_provider'] ?? '').toString().trim();
    final resolvedProvider = providerOverride ??
        fallbackUser?.provider ??
        (metaProviderRaw.isNotEmpty
            ? AuthProviderType.fromId(metaProviderRaw)
            : AuthProviderType.email);

    final now = DateTime.now().toUtc();
    return SkiftUser(
      id: id.isNotEmpty ? id : 'skift_cloud_user',
      displayName: displayName,
      firstName: firstName,
      lastName: lastName,
      email: email,
      avatarUrl: avatarRaw.isNotEmpty ? avatarRaw : null,
      provider: resolvedProvider,
      providerUserId: id.isNotEmpty ? id : null,
      isVerified: emailConfirmedAt.isNotEmpty,
      createdAt:
          DateTime.tryParse((userMap['created_at'] ?? '').toString()) ?? now,
      lastLoginAt:
          DateTime.tryParse((userMap['last_sign_in_at'] ?? '').toString()) ??
              now,
      syncMode: AccountSyncMode.cloudSynced,
    );
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return const <String, dynamic>{};
  }

  Map<String, dynamic>? _extractUserMap(Map<String, dynamic> payload) {
    final nested = payload['user'];
    if (nested is Map<String, dynamic>) return nested;
    if (nested is Map) return Map<String, dynamic>.from(nested);
    if (payload['id'] != null && payload['email'] != null) {
      return payload;
    }
    return null;
  }

  SkiftAuthException _mapDioError(
    DioException e, {
    required String fallbackMessage,
  }) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.connectionError) {
      return const SkiftAuthException(
        'Cannot reach Skift Cloud right now. Check your internet connection and try again.',
        code: 'network_unreachable',
      );
    }

    final data = _asMap(e.response?.data);
    final rawCode = (data['error_code'] ?? data['code'] ?? data['error'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final rawMsg =
        (data['msg'] ?? data['message'] ?? data['error_description'] ?? '')
            .toString()
            .trim();
    final lowerMsg = rawMsg.toLowerCase();

    if (rawCode == 'invalid_credentials' ||
        rawCode == 'invalid_grant' ||
        lowerMsg.contains('invalid login credentials')) {
      return const SkiftAuthException(
        'Incorrect email or password. Please try again.',
        code: 'invalid_credentials',
      );
    }
    if (rawCode == 'email_not_confirmed' ||
        lowerMsg.contains('email not confirmed')) {
      return const SkiftAuthException(
        'Please verify your email first. Check your inbox for the link from Skift.',
        code: 'email_not_confirmed',
      );
    }
    if (rawCode == 'user_already_exists' ||
        rawCode == 'email_exists' ||
        lowerMsg.contains('already registered') ||
        lowerMsg.contains('already exists')) {
      return const SkiftAuthException(
        'An account with this email address already exists. Please sign in instead.',
        code: 'email_already_exists',
      );
    }
    if (lowerMsg.contains('plus-addressed') ||
        lowerMsg.contains('email aliases containing') ||
        lowerMsg.contains('domain is not allowed') ||
        lowerMsg.contains('email address is not supported') ||
        lowerMsg.contains('invalid dot placement') ||
        lowerMsg.contains('consecutive dots')) {
      return SkiftAuthException(
        rawMsg,
        code: 'invalid_email',
      );
    }
    if (lowerMsg.contains('database error saving new user') ||
        lowerMsg.contains('database error updating user') ||
        lowerMsg.contains('database') ||
        lowerMsg.contains('postgres') ||
        lowerMsg.contains('sqlstate')) {
      return const SkiftAuthException(
        'This email address is not supported or is already linked to an existing account. Please sign in or use a different email address.',
        code: 'email_not_eligible',
      );
    }
    if (rawCode == 'over_email_send_rate_limit' ||
        rawCode == 'over_request_rate_limit' ||
        e.response?.statusCode == 429) {
      return const SkiftAuthException(
        'Too many email requests right now. Please wait a minute and try again.',
        code: 'rate_limited',
      );
    }
    if (rawCode == 'weak_password') {
      return SkiftAuthException(
        rawMsg.isNotEmpty
            ? rawMsg
            : 'Choose a stronger password (at least 8 characters with letters and numbers).',
        code: 'weak_password',
      );
    }

    return SkiftAuthException(
      rawMsg.isNotEmpty ? rawMsg : fallbackMessage,
      code: rawCode.isNotEmpty ? rawCode : 'supabase_auth_error',
    );
  }
}
