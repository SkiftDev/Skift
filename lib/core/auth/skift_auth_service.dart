import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cloud/skift_cloud_sync_service.dart';
import '../config/app_config.dart';
import '../models/profile_avatars.dart';
import '../spotify/spotify_playlist_sync_service.dart';
import '../spotify/spotify_web_session_service.dart';
import 'auth_crypto.dart';
import 'auth_models.dart';
import 'auth_storage.dart';
import 'oauth_config.dart';
import 'social_oauth_service.dart';
import 'supabase_auth_client.dart';

/// Outcome of an email change request (cloud confirmation or immediate update).
class EmailChangeResult {
  const EmailChangeResult({
    required this.session,
    required this.requestedEmail,
    this.requiresConfirmation = false,
  });

  final AuthSession session;
  final String requestedEmail;
  final bool requiresConfirmation;
}

/// Unified authentication service supporting:
/// 1. Supabase Cloud Email + Password Sign Up, Sign In, Token Refresh, and
///    Resend-powered Password Recovery (`noreply@larrbi.app`), with PBKDF2
///    on-device vault fallback when cloud mode is not enabled.
/// 2. Real OAuth 2.0 Sign-In with Google, Facebook, and Spotify.
/// 3. Persistent session hydration, profile updates, and clean Sign Out.
class SkiftAuthService {
  SkiftAuthService({
    AuthStorage? storage,
    SocialOAuthService? socialOAuth,
    SkiftOAuthConfig? oauthConfig,
    SkiftSupabaseAuthClient? supabaseClient,
    SpotifyWebSessionService? spotifyWebSession,
  })  : _vault = AuthVaultStore(storage ?? SecureAuthStorage()),
        _supabase = supabaseClient,
        _spotifyWebSession = spotifyWebSession ?? SpotifyWebSessionService(),
        socialOAuth = socialOAuth ??
            SocialOAuthService(
              config: oauthConfig ?? SkiftOAuthConfig.fromEnvironment(),
            );

  /// Production factory wired to Skift's Supabase Auth project (`larrbi.app`).
  factory SkiftAuthService.cloud({
    SkiftAppConfig? config,
    AuthStorage? storage,
    SocialOAuthService? socialOAuth,
    SkiftOAuthConfig? oauthConfig,
    SpotifyWebSessionService? spotifyWebSession,
  }) {
    final resolvedConfig = config ?? SkiftAppConfig.initial();
    return SkiftAuthService(
      storage: storage,
      socialOAuth: socialOAuth,
      oauthConfig: oauthConfig,
      spotifyWebSession: spotifyWebSession,
      supabaseClient: resolvedConfig.isSupabaseConfigured
          ? SkiftSupabaseAuthClient(config: resolvedConfig)
          : null,
    );
  }

  final AuthVaultStore _vault;
  final SkiftSupabaseAuthClient? _supabase;
  final SpotifyWebSessionService _spotifyWebSession;
  final SocialOAuthService socialOAuth;

  bool get isCloudEnabled => _supabase != null && _supabase.isConfigured;

  SkiftOAuthConfig get oauthConfig => socialOAuth.config;

  /// Fast, zero-network session hydration for cold start before Frame 1.
  /// Returns the cached local session immediately; any expired token refresh is
  /// deferred to background reconciliation after the first frame renders.
  Future<AuthSession?> hydrateSessionFast() async {
    return _vault.loadSession();
  }

  /// Hydrates the persisted session on app start.
  ///
  /// For expired Spotify PKCE sessions that include a `refreshToken`,
  /// automatically refreshes the access token before clearing the session.
  Future<AuthSession?> hydrateSession() async {
    final session = await _vault.loadSession();
    if (session == null) return null;

    if (session.user.syncMode == AccountSyncMode.cloudSynced &&
        isCloudEnabled) {
      final expiresSoon = session.expiresAt != null &&
          DateTime.now()
              .toUtc()
              .add(const Duration(seconds: 60))
              .isAfter(session.expiresAt!);
      if (session.isExpired || expiresSoon) {
        final refresh = (session.refreshToken ?? '').trim();
        if (refresh.isEmpty) {
          if (session.isExpired) {
            await _vault.clearSession();
            return null;
          }
          return session;
        }
        try {
          final refreshed = await _supabase!.refreshSession(refresh);
          await _vault.saveSession(refreshed);
          return refreshed;
        } on SkiftAuthException catch (e) {
          if (e.code == 'network_unreachable' && !session.isExpired) {
            return session;
          }
          await _vault.clearSession();
          return null;
        } catch (_) {
          if (!session.isExpired) return session;
          await _vault.clearSession();
          return null;
        }
      }
      return session;
    }

    if (session.isExpired && session.user.provider != AuthProviderType.email) {
      if (session.user.provider == AuthProviderType.spotify &&
          session.refreshToken ==
              SpotifyWebSessionService.webSessionRefreshMarker) {
        if (await _spotifyWebSession.hasStoredSession()) {
          try {
            final refreshed = await _refreshSpotifyWebSession(session);
            await _vault.saveSession(refreshed);
            return refreshed;
          } catch (_) {
            // Keep cached Spotify session while offline; bearer refreshes on demand.
            return session;
          }
        }
      } else if (session.user.provider == AuthProviderType.spotify &&
          (session.refreshToken ?? '').trim().isNotEmpty) {
        try {
          final refreshed = await socialOAuth.refreshSpotifySession(session);
          await _vault.saveSession(refreshed);
          return refreshed;
        } catch (_) {
          // Fall through to clearing the expired session.
        }
      }
      await _vault.clearSession();
      return null;
    }
    return session;
  }

  /// Ensures a Supabase Cloud session has a valid (non-expiring) JWT access
  /// token, refreshing via `refresh_token` if needed and persisting the new tokens.
  Future<AuthSession?> ensureValidCloudSession(
    AuthSession current, {
    bool forceRefresh = false,
  }) async {
    if (current.user.syncMode != AccountSyncMode.cloudSynced ||
        !isCloudEnabled) {
      return null;
    }
    final expiresSoon = current.expiresAt != null &&
        DateTime.now()
            .toUtc()
            .add(const Duration(seconds: 60))
            .isAfter(current.expiresAt!);
    if (!forceRefresh && !current.isExpired && !expiresSoon) {
      return current;
    }
    final refresh = (current.refreshToken ?? '').trim();
    if (refresh.isEmpty) {
      return current.isExpired ? null : current;
    }
    final refreshed = await _supabase!.refreshSession(refresh);
    await _vault.saveSession(refreshed);
    return refreshed;
  }

  /// Ensures a Spotify session has a valid (non-expiring) access token,
  /// refreshing via `refresh_token` if needed and persisting the new tokens.
  Future<AuthSession?> ensureValidSpotifySession(
    AuthSession current, {
    bool forceRefresh = false,
  }) async {
    if (current.user.provider != AuthProviderType.spotify) return null;
    final expiresSoon = current.expiresAt != null &&
        DateTime.now()
            .toUtc()
            .add(const Duration(seconds: 60))
            .isAfter(current.expiresAt!);
    if (!forceRefresh && !current.isExpired && !expiresSoon) {
      return current;
    }
    if (current.refreshToken ==
        SpotifyWebSessionService.webSessionRefreshMarker) {
      final refreshed = await _refreshSpotifyWebSession(
        current,
        force: forceRefresh,
      );
      await _vault.saveSession(refreshed);
      return refreshed;
    }
    if ((current.refreshToken ?? '').trim().isEmpty) {
      return current.isExpired ? null : current;
    }
    final refreshed = await socialOAuth.refreshSpotifySession(current);
    await _vault.saveSession(refreshed);
    return refreshed;
  }

  Future<AuthSession> _refreshSpotifyWebSession(
    AuthSession current, {
    bool force = false,
  }) async {
    final fresh = await _spotifyWebSession.refreshAccessToken(force: force);
    return current.copyWith(
      accessToken: fresh.accessToken,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        fresh.expiresAtMs,
        isUtc: true,
      ),
    );
  }

  Future<AuthSession> _signInWithSpotifyWebSession() async {
    try {
      final spDc = await _spotifyWebSession.signInWithWebView();
      if (spDc == null || spDc.trim().isEmpty) {
        throw const SkiftAuthException(
          'Spotify sign-in was cancelled.',
          code: 'oauth_cancelled',
          isCancelled: true,
        );
      }
      final profile = await _spotifyWebSession.fetchCurrentUserProfile();
      final now = DateTime.now().toUtc();
      final nameParts = profile.displayName
          .split(RegExp(r'\s+'))
          .where((p) => p.isNotEmpty)
          .toList();
      final user = SkiftUser(
        id: 'spotify_${profile.id}',
        displayName: profile.displayName,
        firstName: nameParts.isNotEmpty ? nameParts.first : '',
        lastName: nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '',
        email: profile.email.isNotEmpty
            ? profile.email
            : 'spotify_${profile.id}@spotify.larrbi.local',
        avatarUrl: profile.avatarUrl,
        provider: AuthProviderType.spotify,
        providerUserId: profile.id,
        isVerified: profile.email.isNotEmpty,
        createdAt: now,
        lastLoginAt: now,
        syncMode: AccountSyncMode.oauthDirect,
      );
      return AuthSession(
        user: user,
        accessToken: profile.accessToken,
        refreshToken: SpotifyWebSessionService.webSessionRefreshMarker,
        signedInAt: now,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          profile.expiresAtMs,
          isUtc: true,
        ),
      );
    } on SkiftAuthException {
      rethrow;
    } on SpotifySyncException catch (e) {
      throw SkiftAuthException(e.message, code: e.code);
    } catch (e) {
      throw SkiftAuthException(
        'Spotify sign-in failed: $e',
        code: 'spotify_web_signin_failed',
      );
    }
  }

  /// Registers a new email/password account and immediately creates a session.
  Future<AuthSession> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
    String? firstName,
    String? lastName,
  }) async {
    final nameErr = AuthCrypto.validateFullName(fullName);
    if (nameErr != null) {
      throw SkiftAuthException(nameErr, code: 'invalid_name');
    }
    final emailErr = AuthCrypto.validateSignUpEmail(email);
    if (emailErr != null) {
      throw SkiftAuthException(emailErr, code: 'invalid_email');
    }
    final passwordErr = AuthCrypto.validatePassword(password);
    if (passwordErr != null) {
      throw SkiftAuthException(passwordErr, code: 'invalid_password');
    }

    final normalizedEmail = email.trim().toLowerCase();
    final cleanedName = fullName.trim().replaceAll(RegExp(r'\s+'), ' ');
    final nameParts = cleanedName.split(' ');
    final resolvedFirst = (firstName ?? '').trim().isNotEmpty
        ? firstName!.trim().replaceAll(RegExp(r'\s+'), ' ')
        : nameParts.first;
    final resolvedLast = lastName != null
        ? lastName.trim().replaceAll(RegExp(r'\s+'), ' ')
        : (nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '');

    if (isCloudEnabled) {
      final result = await _supabase!.signUpWithEmail(
        email: normalizedEmail,
        password: password,
        fullName: cleanedName,
        firstName: resolvedFirst,
        lastName: resolvedLast,
      );
      if (result.requiresEmailConfirmation || result.session == null) {
        throw SkiftAuthException(
          'Verification link sent to $normalizedEmail. Confirm your email from Skift, then sign in.',
          code: 'email_confirmation_required',
        );
      }
      await _vault.saveSession(result.session!);
      return result.session!;
    }

    final accounts = await _vault.loadLocalAccounts();
    final candidateCanonical = AuthCrypto.canonicalizeEmail(normalizedEmail);
    final duplicateExists = accounts.containsKey(normalizedEmail) ||
        (candidateCanonical != null &&
            accounts.keys.any(
              (existingEmail) =>
                  AuthCrypto.canonicalizeEmail(existingEmail) ==
                  candidateCanonical,
            ));
    if (duplicateExists) {
      throw const SkiftAuthException(
        'An account with this email already exists. Switch to Sign In instead.',
        code: 'email_already_exists',
      );
    }

    final now = DateTime.now().toUtc();
    final saltHex = AuthCrypto.randomHex(16);
    final hash = AuthCrypto.derivePasswordHash(password, saltHex);
    final account = StoredLocalAccount(
      id: 'skift_${AuthCrypto.randomHex(8)}',
      displayName: cleanedName,
      firstName: resolvedFirst,
      lastName: resolvedLast,
      email: normalizedEmail,
      saltHex: saltHex,
      passwordHash: hash,
      createdAt: now,
      lastLoginAt: now,
    );

    accounts[normalizedEmail] = account;
    await _vault.saveLocalAccounts(accounts);

    final session = AuthSession(
      user: account.toUser(),
      accessToken: 'skift_local_${AuthCrypto.randomBase64Url(32)}',
      signedInAt: now,
    );
    await _vault.saveSession(session);
    return session;
  }

  /// Authenticates an existing email/password account against its PBKDF2 hash.
  Future<AuthSession> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final emailErr = AuthCrypto.validateEmail(email);
    if (emailErr != null) {
      throw SkiftAuthException(emailErr, code: 'invalid_email');
    }
    if (password.isEmpty) {
      throw const SkiftAuthException(
        'Enter your password.',
        code: 'empty_password',
      );
    }

    final normalizedEmail = email.trim().toLowerCase();

    if (isCloudEnabled) {
      final session = await _supabase!.signInWithEmail(
        email: normalizedEmail,
        password: password,
      );
      await _vault.saveSession(session);
      return session;
    }

    final accounts = await _vault.loadLocalAccounts();
    final account = accounts[normalizedEmail];
    if (account == null) {
      throw const SkiftAuthException(
        'No Skift account found for this email. Create an account first.',
        code: 'account_not_found',
      );
    }

    final candidateHash = AuthCrypto.derivePasswordHash(
      password,
      account.saltHex,
      iterations: account.iterations,
    );
    if (!AuthCrypto.constantTimeEquals(candidateHash, account.passwordHash)) {
      throw const SkiftAuthException(
        'Incorrect email or password. Please try again.',
        code: 'invalid_credentials',
      );
    }

    final now = DateTime.now().toUtc();
    final updated = account.copyWith(lastLoginAt: now);
    accounts[normalizedEmail] = updated;
    await _vault.saveLocalAccounts(accounts);

    final session = AuthSession(
      user: updated.toUser(),
      accessToken: 'skift_local_${AuthCrypto.randomBase64Url(32)}',
      signedInAt: now,
    );
    await _vault.saveSession(session);
    return session;
  }

  /// Sends a Supabase password recovery email via Resend (`noreply@larrbi.app`).
  Future<void> sendPasswordResetEmail({required String email}) async {
    final emailErr = AuthCrypto.validateEmail(email);
    if (emailErr != null) {
      throw SkiftAuthException(emailErr, code: 'invalid_email');
    }
    if (!isCloudEnabled) {
      throw const SkiftAuthException(
        'Cloud password reset is unavailable in local-only mode.',
        code: 'supabase_not_configured',
      );
    }
    await _supabase!.sendPasswordResetEmail(email: email.trim().toLowerCase());
  }

  /// Resets the password of an existing on-device Skift email account.
  Future<void> resetLocalPassword({
    required String email,
    required String newPassword,
  }) async {
    final emailErr = AuthCrypto.validateEmail(email);
    if (emailErr != null) {
      throw SkiftAuthException(emailErr, code: 'invalid_email');
    }
    final passErr = AuthCrypto.validatePassword(newPassword);
    if (passErr != null) {
      throw SkiftAuthException(passErr, code: 'invalid_password');
    }

    final normalizedEmail = email.trim().toLowerCase();
    final accounts = await _vault.loadLocalAccounts();
    final existing = accounts[normalizedEmail];
    if (existing == null) {
      throw const SkiftAuthException(
        'No local Skift account exists for that email address.',
        code: 'account_not_found',
      );
    }

    final newSalt = AuthCrypto.randomHex(16);
    final newHash = AuthCrypto.derivePasswordHash(newPassword, newSalt);
    accounts[normalizedEmail] = existing.copyWith(
      saltHex: newSalt,
      passwordHash: newHash,
    );
    await _vault.saveLocalAccounts(accounts);
  }

  /// Runs real OAuth 2.0 sign-in for Google, Facebook, or Spotify.
  ///
  /// - **Google & Facebook (Cloud enabled):** Uses the `auth.skiftmusic.cv`
  ///   Cloudflare Worker bridge (or Supabase GoTrue OAuth 2.0 PKCE when no
  ///   bridge URL is configured), keeping OAuth client secrets off the mobile
  ///   binary and yielding a full Supabase Cloud session (`cloudSynced`).
  Future<AuthSession> signInWithSocial(AuthProviderType provider) async {
    if (isCloudEnabled &&
        (provider == AuthProviderType.google ||
            provider == AuthProviderType.facebook)) {
      final supabase = _supabase!;
      final AuthSession session;
      if (supabase.hasAuthBridge) {
        final bridgeResult = await socialOAuth.launchAuthBridgeOAuth(
          provider: provider,
          bridgeBaseUrl: supabase.authBridgeUrl,
        );
        if (bridgeResult.youtubeToken != null) {
          await _vault.saveGoogleYouTubeToken(bridgeResult.youtubeToken!);
        }
        session = await supabase.verifyTokenHash(
          provider: provider,
          tokenHash: bridgeResult.tokenHash,
          verifyType: bridgeResult.verifyType,
          fallbackFullName: bridgeResult.displayName,
          fallbackAvatarUrl: bridgeResult.avatarUrl,
        );
      } else {
        final scopes = provider == AuthProviderType.google
            ? 'openid email profile'
            : 'email,public_profile';
        final pkceResult = await socialOAuth.launchSupabasePkceOAuth(
          provider: provider,
          buildAuthorizeUri: ({
            required String redirectTo,
            required String codeChallenge,
          }) =>
              supabase.buildOAuthAuthorizeUri(
            provider: provider,
            redirectTo: redirectTo,
            codeChallenge: codeChallenge,
            scopes: scopes,
          ),
        );
        session = await supabase.exchangePkceCode(
          provider: provider,
          authCode: pkceResult.code,
          codeVerifier: pkceResult.codeVerifier,
        );
      }
      await _vault.saveSession(session);
      return session;
    }

    var session = provider == AuthProviderType.spotify &&
            _spotifyWebSession.isSupportedPlatform
        ? await _signInWithSpotifyWebSession()
        : await socialOAuth.authenticate(provider);
    final preset = SkiftProfileAvatars.fromUri(
      await _vault.loadPreset(session.user),
    );
    if (preset != null) {
      session = session.copyWith(
        user: session.user.copyWith(avatarUrl: preset.uri),
      );
    }
    await _vault.saveSession(session);
    return session;
  }

  /// Confirms the user's Skift password to link their Facebook account to an
  /// existing Skift cloud account and persists the resulting session.
  Future<AuthSession> confirmFacebookAccountLink({
    required PendingFacebookLink pendingLink,
    String? email,
    String password = '',
    bool createNewAccount = false,
  }) async {
    if (!isCloudEnabled) {
      throw const SkiftAuthException(
        'Cloud authentication is not configured for this build.',
        code: 'supabase_not_configured',
      );
    }
    final session = await _supabase!.completeFacebookAccountLink(
      pendingLink: pendingLink,
      email: email,
      password: password,
      createNewAccount: createNewAccount,
    );
    await _vault.saveSession(session);
    return session;
  }

  /// Updates the display name on the active session (and local vault if email).
  /// Updates the signed-in user's profile avatar URL (either a bundled
  /// `larrbi-avatar://` character URI or an external OAuth photo URL).
  Future<AuthSession> updateAvatarUrl(
    AuthSession current,
    String? avatarUrl,
  ) async {
    final cleaned = (avatarUrl ?? '').trim();
    if (current.user.syncMode == AccountSyncMode.cloudSynced &&
        isCloudEnabled) {
      final updatedSession = await _supabase!.updateAvatarUrl(
        current,
        avatarUrl: cleaned.isEmpty ? null : cleaned,
      );
      await _vault.saveSession(updatedSession);
      return updatedSession;
    }

    final updatedUser = current.user.copyWith(
      avatarUrl: cleaned.isNotEmpty ? cleaned : null,
      clearAvatarUrl: cleaned.isEmpty,
    );
    final updatedSession = current.copyWith(user: updatedUser);
    if (updatedUser.provider != AuthProviderType.email) {
      await _vault.savePreset(
        updatedUser,
        SkiftProfileAvatars.fromUri(cleaned)?.uri,
      );
    }
    await _vault.saveSession(updatedSession);

    if (updatedUser.provider == AuthProviderType.email) {
      final accounts = await _vault.loadLocalAccounts();
      final existing = accounts[updatedUser.email.toLowerCase()];
      if (existing != null) {
        accounts[updatedUser.email.toLowerCase()] = existing.copyWith(
          avatarUrl: cleaned.isNotEmpty ? cleaned : null,
          clearAvatarUrl: cleaned.isEmpty,
        );
        await _vault.saveLocalAccounts(accounts);
      }
    }

    return updatedSession;
  }

  Future<AuthSession> updateDisplayName(
    AuthSession current,
    String newFullName,
  ) async {
    final nameErr = AuthCrypto.validateFullName(newFullName);
    if (nameErr != null) {
      throw SkiftAuthException(nameErr, code: 'invalid_name');
    }
    final cleaned = newFullName.trim().replaceAll(RegExp(r'\s+'), ' ');
    final parts = cleaned.split(' ');
    final resolvedFirst = parts.first;
    final resolvedLast = parts.length > 1 ? parts.sublist(1).join(' ') : '';

    if (current.user.syncMode == AccountSyncMode.cloudSynced &&
        isCloudEnabled) {
      final updatedSession = await _supabase!.updateDisplayName(
        current,
        fullName: cleaned,
        firstName: resolvedFirst,
        lastName: resolvedLast,
      );
      await _vault.saveSession(updatedSession);
      return updatedSession;
    }

    final updatedUser = current.user.copyWith(
      displayName: cleaned,
      firstName: resolvedFirst,
      lastName: resolvedLast,
    );
    final updatedSession = current.copyWith(user: updatedUser);
    await _vault.saveSession(updatedSession);

    if (updatedUser.provider == AuthProviderType.email) {
      final accounts = await _vault.loadLocalAccounts();
      final existing = accounts[updatedUser.email.toLowerCase()];
      if (existing != null) {
        accounts[updatedUser.email.toLowerCase()] = existing.copyWith(
          displayName: cleaned,
          firstName: updatedUser.firstName,
          lastName: updatedUser.lastName,
        );
        await _vault.saveLocalAccounts(accounts);
      }
    }

    return updatedSession;
  }

  /// Verifies the user's current password and updates their account email.
  Future<EmailChangeResult> changeEmail(
    AuthSession current, {
    required String newEmail,
    required String currentPassword,
  }) async {
    if (current.user.provider != AuthProviderType.email) {
      throw SkiftAuthException(
        'Email is managed by ${current.user.provider.displayName} for this sign-in method.',
        code: 'oauth_managed_email',
      );
    }

    final emailErr = AuthCrypto.validateSignUpEmail(newEmail);
    if (emailErr != null) {
      throw SkiftAuthException(emailErr, code: 'invalid_email');
    }
    if (currentPassword.isEmpty) {
      throw const SkiftAuthException(
        'Enter your current password to confirm this email change.',
        code: 'empty_password',
      );
    }

    final normalizedNew = newEmail.trim().toLowerCase();
    final normalizedOld = current.user.email.trim().toLowerCase();
    if (normalizedNew == normalizedOld) {
      throw const SkiftAuthException(
        'Enter a different email address than your current one.',
        code: 'same_email',
      );
    }

    if (current.user.syncMode == AccountSyncMode.cloudSynced &&
        isCloudEnabled) {
      // Re-authenticate with current credentials before allowing email mutation.
      final verifiedSession = await _supabase!.signInWithEmail(
        email: normalizedOld,
        password: currentPassword,
      );
      final result = await _supabase.updateEmail(
        verifiedSession,
        newEmail: normalizedNew,
      );
      await _vault.saveSession(result.session);
      return EmailChangeResult(
        session: result.session,
        requestedEmail: result.requestedEmail,
        requiresConfirmation: result.requiresConfirmation,
      );
    }

    final accounts = await _vault.loadLocalAccounts();
    final newCanonical = AuthCrypto.canonicalizeEmail(normalizedNew);
    final oldCanonical = AuthCrypto.canonicalizeEmail(normalizedOld);
    final collision = accounts.containsKey(normalizedNew) ||
        (newCanonical != null &&
            newCanonical != oldCanonical &&
            accounts.keys.any(
              (existingEmail) =>
                  existingEmail != normalizedOld &&
                  AuthCrypto.canonicalizeEmail(existingEmail) == newCanonical,
            ));
    if (collision) {
      throw const SkiftAuthException(
        'Another account is already using that email address.',
        code: 'email_already_exists',
      );
    }

    final existing = accounts[normalizedOld];
    if (existing != null) {
      final candidateHash = AuthCrypto.derivePasswordHash(
        currentPassword,
        existing.saltHex,
        iterations: existing.iterations,
      );
      if (!AuthCrypto.constantTimeEquals(candidateHash, existing.passwordHash)) {
        throw const SkiftAuthException(
          'Current password is incorrect.',
          code: 'invalid_credentials',
        );
      }
      accounts.remove(normalizedOld);
      accounts[normalizedNew] = existing.copyWith(email: normalizedNew);
      await _vault.saveLocalAccounts(accounts);
    }

    final updatedSession = current.copyWith(
      user: current.user.copyWith(email: normalizedNew, isVerified: false),
    );
    await _vault.saveSession(updatedSession);
    return EmailChangeResult(
      session: updatedSession,
      requestedEmail: normalizedNew,
      requiresConfirmation: false,
    );
  }

  /// Verifies the user's current password and updates to a new strong password.
  Future<AuthSession> changePassword(
    AuthSession current, {
    required String currentPassword,
    required String newPassword,
  }) async {
    if (current.user.provider != AuthProviderType.email) {
      throw SkiftAuthException(
        'Password is managed by ${current.user.provider.displayName} for this account.',
        code: 'oauth_managed_password',
      );
    }
    if (currentPassword.isEmpty) {
      throw const SkiftAuthException(
        'Enter your current password.',
        code: 'empty_password',
      );
    }
    final newPassErr = AuthCrypto.validatePassword(newPassword);
    if (newPassErr != null) {
      throw SkiftAuthException(newPassErr, code: 'invalid_password');
    }
    if (currentPassword == newPassword) {
      throw const SkiftAuthException(
        'Your new password must be different from your current password.',
        code: 'same_password',
      );
    }

    final normalizedEmail = current.user.email.trim().toLowerCase();

    if (current.user.syncMode == AccountSyncMode.cloudSynced &&
        isCloudEnabled) {
      final verifiedSession = await _supabase!.signInWithEmail(
        email: normalizedEmail,
        password: currentPassword,
      );
      final updatedSession = await _supabase.updatePassword(
        verifiedSession,
        newPassword: newPassword,
      );
      await _vault.saveSession(updatedSession);
      return updatedSession;
    }

    final accounts = await _vault.loadLocalAccounts();
    final existing = accounts[normalizedEmail];
    if (existing == null) {
      throw const SkiftAuthException(
        'Could not locate local credentials for this account.',
        code: 'account_not_found',
      );
    }
    final candidateHash = AuthCrypto.derivePasswordHash(
      currentPassword,
      existing.saltHex,
      iterations: existing.iterations,
    );
    if (!AuthCrypto.constantTimeEquals(candidateHash, existing.passwordHash)) {
      throw const SkiftAuthException(
        'Current password is incorrect.',
        code: 'invalid_credentials',
      );
    }

    final newSalt = AuthCrypto.randomHex(16);
    final newHash = AuthCrypto.derivePasswordHash(newPassword, newSalt);
    accounts[normalizedEmail] = existing.copyWith(
      saltHex: newSalt,
      passwordHash: newHash,
    );
    await _vault.saveLocalAccounts(accounts);
    return current;
  }

  /// Resends email verification link for a cloud account.
  Future<void> resendVerificationEmail(AuthSession current) async {
    if (!isCloudEnabled || current.user.syncMode != AccountSyncMode.cloudSynced) {
      throw const SkiftAuthException(
        'Email verification is only available for Skift Cloud accounts.',
        code: 'supabase_not_configured',
      );
    }
    await _supabase!.resendVerificationEmail(email: current.user.email);
  }

  /// Rotates the active cloud session token and fetches freshest account fields.
  Future<AuthSession> refreshAccountSession(AuthSession current) async {
    if (current.user.syncMode == AccountSyncMode.cloudSynced &&
        isCloudEnabled) {
      final refresh = (current.refreshToken ?? '').trim();
      final updated = refresh.isNotEmpty
          ? await _supabase!.refreshSession(refresh)
          : await _supabase!.fetchCurrentUser(current);
      await _vault.saveSession(updated);
      return updated;
    }
    if (current.user.provider == AuthProviderType.spotify) {
      final updated = await ensureValidSpotifySession(
        current,
        forceRefresh: true,
      );
      if (updated != null) return updated;
    }
    return current;
  }

  /// Revokes all OTHER active cloud sessions while keeping this device signed in.
  Future<void> signOutOtherDevices(AuthSession current) async {
    if (current.user.syncMode != AccountSyncMode.cloudSynced ||
        !isCloudEnabled) {
      throw const SkiftAuthException(
        'Multi-device session revocation requires a Skift Cloud account.',
        code: 'supabase_not_configured',
      );
    }
    await _supabase!.signOut(current.accessToken, scope: 'others');
  }

  Future<void> signOut({bool allDevices = false}) async {
    final active = await _vault.loadSession();
    if (isCloudEnabled &&
        active != null &&
        active.user.syncMode == AccountSyncMode.cloudSynced) {
      await _supabase!.signOut(
        active.accessToken,
        scope: allDevices ? 'global' : 'local',
      );
    }
    if (active != null &&
        active.user.provider == AuthProviderType.spotify &&
        active.refreshToken ==
            SpotifyWebSessionService.webSessionRefreshMarker) {
      await _spotifyWebSession.clearSession();
    }
    await _vault.clearSession();
  }
}

/// Riverpod controller managing [AuthState] for the entire app.
class AuthController extends StateNotifier<AuthState> {
  AuthController(
    this._service, {
    SkiftCloudSyncService? cloudSync,
    Future<void> Function()? onCloudStatePulled,
    Duration autoSyncDebounce = const Duration(milliseconds: 1200),
    AuthSession? initialSession,
    bool autoHydrate = true,
  })  : _cloudSync = cloudSync,
        _onCloudStatePulled = onCloudStatePulled,
        _autoSyncDebounce = autoSyncDebounce,
        super(
          AuthState(
            session: initialSession,
            isHydrated: initialSession != null || !autoHydrate,
          ),
        ) {
    if (autoHydrate && initialSession == null) {
      hydrate();
    }
  }

  final SkiftAuthService _service;
  final SkiftCloudSyncService? _cloudSync;
  final Future<void> Function()? _onCloudStatePulled;
  final Duration _autoSyncDebounce;

  Timer? _autoSyncTimer;
  Future<CloudSyncResult>? _pushInFlight;
  bool _resyncRequested = false;

  Future<AuthSession?> ensureValidCloudSession({
    bool forceRefresh = false,
  }) async {
    final current = state.session;
    if (current == null ||
        current.user.syncMode != AccountSyncMode.cloudSynced) {
      return null;
    }
    try {
      final updated = await _service.ensureValidCloudSession(
        current,
        forceRefresh: forceRefresh,
      );
      if (updated != null &&
          mounted &&
          (updated.accessToken != current.accessToken ||
              updated.expiresAt != current.expiresAt)) {
        state = state.copyWith(session: updated);
      }
      return updated ?? current;
    } catch (_) {
      return current.isExpired ? null : current;
    }
  }

  CloudSessionRefresher get _cloudSessionRefresher =>
      ({bool forceRefresh = false}) =>
          ensureValidCloudSession(forceRefresh: forceRefresh);

  Future<void> _notifyCloudStatePulled() async {
    final cb = _onCloudStatePulled;
    if (cb == null) return;
    try {
      await cb();
    } catch (_) {}
  }

  void _triggerCloudReconcile(AuthSession? session) {
    final sync = _cloudSync;
    if (sync == null || session == null) return;
    if (!sync.canSyncSession(session)) {
      unawaited(_prepareLocalStorageForNonCloudSession(session));
      return;
    }
    unawaited(_reconcileAndReload(session));
  }

  Future<void> _prepareLocalStorageForNonCloudSession(
    AuthSession session,
  ) async {
    final sync = _cloudSync;
    if (sync == null) return;
    final cleared = await sync.prepareLocalStorageForUser(session.user.id);
    if (cleared) {
      await _notifyCloudStatePulled();
    }
  }

  Future<CloudSyncResult> _reconcileAndReload(AuthSession session) async {
    final sync = _cloudSync;
    if (sync == null || !sync.canSyncSession(session)) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    final res = await sync.reconcileOnSessionStart(
      session,
      refreshSession: _cloudSessionRefresher,
    );
    if (res.synced && res.modifiedLocal) {
      await _notifyCloudStatePulled();
    }
    return res;
  }

  /// Marks local library state as dirty and schedules an automatic background
  /// push to Supabase whenever the user is signed in to Skift Cloud.
  ///
  /// Rapid edits (e.g. liking several tracks or tweaking FX settings) are
  /// coalesced into a single serialized upsert so no mutations are dropped.
  void scheduleAutoSync({
    bool immediate = false,
    bool playlistsChanged = false,
  }) {
    final sync = _cloudSync;
    if (sync == null) return;
    unawaited(
      _markAndScheduleAutoSync(
        sync,
        immediate: immediate,
        playlistsChanged: playlistsChanged,
      ),
    );
  }

  Future<void> _markAndScheduleAutoSync(
    SkiftCloudSyncService sync, {
    required bool immediate,
    required bool playlistsChanged,
  }) async {
    await sync.markLocalDirty(playlistsChanged: playlistsChanged);
    if (!mounted) return;
    final current = state.session;
    if (current == null || !sync.canSyncSession(current)) return;

    _autoSyncTimer?.cancel();
    if (immediate || _autoSyncDebounce == Duration.zero) {
      unawaited(_runSerializedPush());
      return;
    }
    _autoSyncTimer = Timer(_autoSyncDebounce, () {
      if (!mounted) return;
      unawaited(_runSerializedPush());
    });
  }

  /// Immediately pushes any pending dirty library edits (e.g. on app pause
  /// or right before sign-out).
  Future<CloudSyncResult> flushPendingAutoSync() async {
    final sync = _cloudSync;
    final current = state.session;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
    if (sync == null || current == null || !sync.canSyncSession(current)) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    final dirty = await sync.hasPendingLocalChanges();
    if (!dirty && _pushInFlight == null) {
      return const CloudSyncResult(synced: true, direction: 'skipped');
    }
    return _runSerializedPush();
  }

  /// Called when the app returns to the foreground: pushes any offline/dirty
  /// edits or pulls newer changes made on another device / `larrbi.app`.
  Future<CloudSyncResult> reconcileCloudOnResume() async {
    final sync = _cloudSync;
    final current = state.session;
    if (sync == null || current == null || !sync.canSyncSession(current)) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    return _reconcileAndReload(current);
  }

  Future<CloudSyncResult> _runSerializedPush() async {
    if (_pushInFlight != null) {
      _resyncRequested = true;
      return _pushInFlight!;
    }
    final future = _executePushLoop();
    _pushInFlight = future;
    try {
      return await future;
    } finally {
      _pushInFlight = null;
    }
  }

  Future<CloudSyncResult> _executePushLoop() async {
    final sync = _cloudSync;
    if (sync == null) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    CloudSyncResult last =
        const CloudSyncResult(synced: false, direction: 'skipped');
    do {
      _resyncRequested = false;
      final current = state.session;
      if (!mounted || current == null || !sync.canSyncSession(current)) {
        return const CloudSyncResult(synced: false, direction: 'skipped');
      }
      last = await sync.pushLocalNow(
        current,
        refreshSession: _cloudSessionRefresher,
      );
      if (!last.synced) {
        // Stop retrying immediately on network/auth failure; dirty flag stays set.
        break;
      }
    } while (_resyncRequested && mounted);
    return last;
  }

  Future<CloudSyncResult> syncCloudNow() async {
    final sync = _cloudSync;
    final current = state.session;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
    if (sync == null || current == null) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    if (!sync.canSyncSession(current)) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    if (_pushInFlight != null) {
      _resyncRequested = true;
      await _pushInFlight;
    }
    return _runSerializedPush();
  }

  Future<CloudSyncResult> pullCloudNow() async {
    final sync = _cloudSync;
    final current = state.session;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
    if (sync == null || current == null) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    final res = await sync.pullCloudNow(
      current,
      refreshSession: _cloudSessionRefresher,
    );
    if (res.synced && res.modifiedLocal) {
      await _notifyCloudStatePulled();
    }
    return res;
  }

  Future<List<CloudBackupSummary>> listCloudBackups() async {
    final sync = _cloudSync;
    final current = state.session;
    if (sync == null || current == null) return const <CloudBackupSummary>[];
    return sync.listCloudBackups(
      current,
      refreshSession: _cloudSessionRefresher,
    );
  }

  Future<CloudBackupSummary> createCloudBackup({required String label}) async {
    final sync = _cloudSync;
    final current = state.session;
    if (sync == null || current == null) {
      throw const SkiftAuthException(
        'Cloud backups require a signed-in Skift Cloud account.',
        code: 'cloud_sync_unavailable',
      );
    }
    return sync.createCloudBackup(
      current,
      label: label,
      refreshSession: _cloudSessionRefresher,
    );
  }

  Future<SkiftCloudSyncSnapshot> restoreCloudBackup(String backupId) async {
    final sync = _cloudSync;
    final current = state.session;
    if (sync == null || current == null) {
      throw const SkiftAuthException(
        'Cloud backups require a signed-in Skift Cloud account.',
        code: 'cloud_sync_unavailable',
      );
    }
    final restored = await sync.restoreCloudBackup(
      current,
      backupId,
      refreshSession: _cloudSessionRefresher,
    );
    await _notifyCloudStatePulled();
    unawaited(_runSerializedPush());
    return restored;
  }

  Future<void> deleteCloudBackup(String backupId) async {
    final sync = _cloudSync;
    final current = state.session;
    if (sync == null || current == null) return;
    await sync.deleteCloudBackup(
      current,
      backupId,
      refreshSession: _cloudSessionRefresher,
    );
  }

  bool get isCloudEnabled => _service.isCloudEnabled;

  SkiftOAuthConfig get oauthConfig => _service.oauthConfig;

  Future<void> hydrate() async {
    try {
      final session = await _service.hydrateSession();
      if (!mounted) return;
      state = state.copyWith(
        session: session,
        clearSession: session == null,
        isHydrated: true,
      );
      _triggerCloudReconcile(session);
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(isHydrated: true);
    }
  }

  void clearMessages() {
    if (state.errorMessage != null || state.infoMessage != null) {
      state = state.copyWith(clearError: true, clearInfo: true);
    }
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(
      isLoading: true,
      activeProviderLoading: AuthProviderType.email,
      clearError: true,
      clearInfo: true,
    );
    try {
      final session = await _service.signInWithEmail(
        email: email,
        password: password,
      );
      if (!mounted) return true;
      state = AuthState(
        session: session,
        isHydrated: true,
        isLoading: false,
      );
      _triggerCloudReconcile(session);
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      final isConfirmPending = e.code == 'email_confirmation_required';
      state = state.copyWith(
        isLoading: false,
        clearActiveProviderLoading: true,
        errorMessage: isConfirmPending ? null : e.message,
        infoMessage: isConfirmPending ? e.message : null,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        clearActiveProviderLoading: true,
        errorMessage: 'Sign-in failed unexpectedly: $e',
      );
      return false;
    }
  }

  Future<bool> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
    String? firstName,
    String? lastName,
  }) async {
    state = state.copyWith(
      isLoading: true,
      activeProviderLoading: AuthProviderType.email,
      clearError: true,
      clearInfo: true,
    );
    try {
      final session = await _service.signUpWithEmail(
        fullName: fullName,
        email: email,
        password: password,
        firstName: firstName,
        lastName: lastName,
      );
      if (!mounted) return true;
      state = AuthState(
        session: session,
        isHydrated: true,
        isLoading: false,
      );
      _triggerCloudReconcile(session);
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      final isConfirmPending = e.code == 'email_confirmation_required';
      state = state.copyWith(
        isLoading: false,
        clearActiveProviderLoading: true,
        errorMessage: isConfirmPending ? null : e.message,
        infoMessage: isConfirmPending ? e.message : null,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        clearActiveProviderLoading: true,
        errorMessage: 'Could not create account: $e',
      );
      return false;
    }
  }

  Future<bool> signInWithProvider(AuthProviderType provider) async {
    state = state.copyWith(
      isLoading: true,
      activeProviderLoading: provider,
      clearPendingFacebookLink: true,
      clearError: true,
      clearInfo: true,
    );
    try {
      final session = await _service.signInWithSocial(provider);
      if (!mounted) return true;
      state = AuthState(
        session: session,
        isHydrated: true,
        isLoading: false,
      );
      _triggerCloudReconcile(session);
      return true;
    } on FacebookAccountLinkRequiredException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        clearActiveProviderLoading: true,
        pendingFacebookLink: e.pendingLink,
        clearError: true,
      );
      return false;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        clearActiveProviderLoading: true,
        errorMessage: e.isCancelled ? null : e.message,
        infoMessage: e.isCancelled ? e.message : null,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        clearActiveProviderLoading: true,
        errorMessage: '${provider.displayName} sign-in failed: $e',
      );
      return false;
    }
  }

  void clearPendingFacebookLink() {
    if (state.pendingFacebookLink != null) {
      state = state.copyWith(clearPendingFacebookLink: true);
    }
  }

  Future<String?> confirmFacebookAccountLink({
    required PendingFacebookLink pendingLink,
    String? email,
    String password = '',
    bool createNewAccount = false,
  }) async {
    try {
      final session = await _service.confirmFacebookAccountLink(
        pendingLink: pendingLink,
        email: email,
        password: password,
        createNewAccount: createNewAccount,
      );
      if (!mounted) return null;
      state = AuthState(
        session: session,
        isHydrated: true,
        isLoading: false,
      );
      _triggerCloudReconcile(session);
      return null;
    } on SkiftAuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not connect Facebook: $e';
    }
  }

  Future<bool> sendPasswordResetEmail({required String email}) async {
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      await _service.sendPasswordResetEmail(email: email);
      if (!mounted) return true;
      state = state.copyWith(
        isLoading: false,
        infoMessage:
            'Password reset link sent to ${email.trim().toLowerCase()}. Check your inbox from Skift.',
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not send password reset email: $e',
      );
      return false;
    }
  }

  Future<bool> resetPassword({
    required String email,
    required String newPassword,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      await _service.resetLocalPassword(
        email: email,
        newPassword: newPassword,
      );
      if (!mounted) return true;
      state = state.copyWith(
        isLoading: false,
        infoMessage: 'Password updated. You can now sign in with your new password.',
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Password reset failed unexpectedly: $e',
      );
      return false;
    }
  }

  Future<bool> updateAvatarUrl(String? avatarUrl) async {
    final current = state.session;
    if (current == null) return false;
    try {
      final updated = await _service.updateAvatarUrl(current, avatarUrl);
      if (!mounted) return true;
      state = state.copyWith(
        session: updated,
        clearError: true,
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(errorMessage: e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        errorMessage: 'Could not update profile picture: $e',
      );
      return false;
    }
  }

  Future<bool> updateDisplayName(String newFullName) async {
    final current = state.session;
    if (current == null) return false;
    try {
      final updated = await _service.updateDisplayName(current, newFullName);
      if (!mounted) return true;
      state = state.copyWith(
        session: updated,
        clearError: true,
        infoMessage: 'Profile name updated.',
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(errorMessage: e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(errorMessage: 'Could not update display name: $e');
      return false;
    }
  }

  Future<AuthSession?> ensureValidSpotifySession({
    bool forceRefresh = false,
  }) async {
    final current = state.session;
    if (current == null || current.user.provider != AuthProviderType.spotify) {
      return null;
    }
    try {
      final updated = await _service.ensureValidSpotifySession(
        current,
        forceRefresh: forceRefresh,
      );
      if (updated != null && mounted && updated.accessToken != current.accessToken) {
        state = state.copyWith(session: updated);
      }
      return updated;
    } catch (_) {
      return null;
    }
  }

  Future<bool> changeEmail({
    required String newEmail,
    required String currentPassword,
  }) async {
    final current = state.session;
    if (current == null) return false;
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      final result = await _service.changeEmail(
        current,
        newEmail: newEmail,
        currentPassword: currentPassword,
      );
      if (!mounted) return true;
      state = state.copyWith(
        session: result.session,
        isLoading: false,
        clearError: true,
        infoMessage: result.requiresConfirmation
            ? 'Confirmation link sent to ${result.requestedEmail}. Verify it to complete the email change.'
            : 'Account email updated to ${result.requestedEmail}.',
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not update email: $e',
      );
      return false;
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final current = state.session;
    if (current == null) return false;
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      final updated = await _service.changePassword(
        current,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      if (!mounted) return true;
      state = state.copyWith(
        session: updated,
        isLoading: false,
        clearError: true,
        infoMessage: 'Password updated successfully.',
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not update password: $e',
      );
      return false;
    }
  }

  Future<bool> resendVerificationEmail() async {
    final current = state.session;
    if (current == null) return false;
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      await _service.resendVerificationEmail(current);
      if (!mounted) return true;
      state = state.copyWith(
        isLoading: false,
        infoMessage:
            'Verification link sent to ${current.user.email}. Check your inbox.',
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not resend verification email: $e',
      );
      return false;
    }
  }

  Future<bool> refreshAccountSession() async {
    final current = state.session;
    if (current == null) return false;
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      final updated = await _service.refreshAccountSession(current);
      if (!mounted) return true;
      state = state.copyWith(
        session: updated,
        isLoading: false,
        infoMessage: 'Account session refreshed.',
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not refresh session: $e',
      );
      return false;
    }
  }

  Future<bool> signOutOtherDevices() async {
    final current = state.session;
    if (current == null) return false;
    state = state.copyWith(isLoading: true, clearError: true, clearInfo: true);
    try {
      await _service.signOutOtherDevices(current);
      if (!mounted) return true;
      state = state.copyWith(
        isLoading: false,
        infoMessage: 'Signed out of all other devices.',
      );
      return true;
    } on SkiftAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not sign out other devices: $e',
      );
      return false;
    }
  }

  Future<void> signOut({bool allDevices = false}) async {
    // Best-effort flush of any pending local library edits before revoking tokens.
    try {
      await flushPendingAutoSync();
    } catch (_) {}
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
    await _service.signOut(allDevices: allDevices);
    await _cloudSync?.clearAllLocalUserData();
    await _notifyCloudStatePulled();
    if (!mounted) return;
    state = const AuthState(
      session: null,
      isHydrated: true,
      isLoading: false,
    );
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
    super.dispose();
  }
}
