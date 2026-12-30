import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/auth/auth_models.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/auth/social_oauth_service.dart';
import 'package:skift_app/core/auth/supabase_auth_client.dart';
import 'package:skift_app/core/cloud/skift_cloud_sync_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/radio_station.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/auth/auth_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockSupabaseResponse {
  const _MockSupabaseResponse(this.body, {this.statusCode = 200});

  final dynamic body;
  final int statusCode;
}

class _MockSupabaseAdapter implements HttpClientAdapter {
  _MockSupabaseAdapter(this.handler);

  final _MockSupabaseResponse Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final res = handler(options);
    final bytes = utf8.encode(jsonEncode(res.body));
    return ResponseBody.fromBytes(
      bytes,
      res.statusCode,
      headers: const {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _testConfig = SkiftAppConfig(
  apiBaseUrl: 'https://larrbi.app',
  webDomainUrl: 'https://larrbi.app',
  supabaseUrl: 'https://kwqpefvsiyakkuirpvtn.supabase.co',
  supabasePublishableKey: 'sb_publishable_-cP8w4q1o7UGcdDJy7NhgQ_fb1pK8q8',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('SkiftAppConfig defaults', () {
    test('defaults to verified Skift Supabase project and larrbi.app domain',
        () {
      final config = SkiftAppConfig.initial();
      expect(config.isSupabaseConfigured, isTrue);
      expect(config.supabaseUrl, 'https://kwqpefvsiyakkuirpvtn.supabase.co');
      expect(
        config.supabasePublishableKey,
        'sb_publishable_-cP8w4q1o7UGcdDJy7NhgQ_fb1pK8q8',
      );
      expect(config.authCallbackUrl, 'https://larrbi.app/auth/callback');
      expect(
        config.passwordResetRedirectUrl,
        'https://larrbi.app/reset-password',
      );
    });
  });

  group('SkiftSupabaseAuthClient & SkiftAuthService cloud lifecycle', () {
    test(
      'sends apikey without Bearer publishable key, handles email confirmation, sign-in, refresh, update, recovery, and logout',
      () async {
        final recorded = <RequestOptions>[];
        final dio = Dio()
          ..httpClientAdapter = _MockSupabaseAdapter((options) {
            recorded.add(options);
            final path = options.uri.path;
            final grant = options.uri.queryParameters['grant_type'];

            if (path.endsWith('/rest/v1/rpc/check_signup_email_policy')) {
              final data = options.data as Map<String, dynamic>;
              if (data['p_email'] == 'j.o.h.n@gmail.com') {
                return const _MockSupabaseResponse({
                  'ok': false,
                  'code': 'email_already_exists',
                  'message':
                      'An account with this email address already exists. Please sign in instead.',
                });
              }
              return const _MockSupabaseResponse({'ok': true});
            }

            if (path.endsWith('/auth/v1/signup')) {
              final data = options.data as Map<String, dynamic>;
              if (data['email'] == 'triggerblock@gmail.com') {
                return const _MockSupabaseResponse(
                  {'msg': 'Database error saving new user'},
                  statusCode: 500,
                );
              }
              if (data['email'] == 'dup@gmail.com') {
                return const _MockSupabaseResponse({
                  'id': 'u-dup',
                  'email': 'dup@gmail.com',
                  'identities': <dynamic>[],
                });
              }
              return const _MockSupabaseResponse({
                'id': 'u-123',
                'email': 'benz@gmail.com',
                'identities': [
                  {'id': 'id-1'},
                ],
                'user_metadata': {
                  'display_name': 'Benz Skift',
                  'first_name': 'Benz',
                  'last_name': 'Skift',
                },
              });
            }

            if (path.endsWith('/auth/v1/token') && grant == 'password') {
              return const _MockSupabaseResponse({
                'access_token': 'user_jwt_initial_123',
                'refresh_token': 'refresh_tok_abc',
                'expires_in': 3600,
                'user': {
                  'id': 'u-123',
                  'email': 'benz@gmail.com',
                  'email_confirmed_at': '2026-12-10T10:00:00Z',
                  'user_metadata': {
                    'display_name': 'Benz Skift',
                    'first_name': 'Benz',
                    'last_name': 'Skift',
                  },
                },
              });
            }

            if (path.endsWith('/auth/v1/token') && grant == 'refresh_token') {
              return const _MockSupabaseResponse({
                'access_token': 'user_jwt_refreshed_456',
                'refresh_token': 'refresh_tok_def',
                'expires_in': 3600,
                'user': {
                  'id': 'u-123',
                  'email': 'benz@gmail.com',
                  'email_confirmed_at': '2026-12-10T10:00:00Z',
                  'user_metadata': {
                    'display_name': 'Benz Skift',
                    'first_name': 'Benz',
                    'last_name': 'Skift',
                  },
                },
              });
            }

            if (path.endsWith('/auth/v1/recover')) {
              return const _MockSupabaseResponse(<String, dynamic>{});
            }

            if (path.endsWith('/auth/v1/user') && options.method == 'PUT') {
              return const _MockSupabaseResponse({
                'id': 'u-123',
                'email': 'benz@gmail.com',
                'email_confirmed_at': '2026-12-10T10:00:00Z',
                'user_metadata': {
                  'display_name': 'Benz Studio',
                  'first_name': 'Benz',
                  'last_name': 'Studio',
                },
              });
            }

            if (path.endsWith('/rest/v1/profiles') &&
                options.method == 'PATCH') {
              return const _MockSupabaseResponse(
                <String, dynamic>{},
                statusCode: 204,
              );
            }

            if (path.endsWith('/auth/v1/logout')) {
              return const _MockSupabaseResponse(
                <String, dynamic>{},
                statusCode: 204,
              );
            }

            throw StateError('Unexpected URL: ${options.method} ${options.uri}');
          });

        final storage = InMemoryAuthStorage();
        final supabase = SkiftSupabaseAuthClient(config: _testConfig, dio: dio);
        final service = SkiftAuthService(
          storage: storage,
          supabaseClient: supabase,
        );
        final controller = AuthController(service, autoHydrate: false);

        expect(controller.isCloudEnabled, isTrue);

        // 1. Signup when email confirmation is required -> sets infoMessage, no error
        final signedUpImmediate = await controller.signUpWithEmail(
          fullName: 'Benz Skift',
          firstName: 'Benz',
          lastName: 'Skift',
          email: 'benz@gmail.com',
          password: 'SoundPassword99!',
        );
        expect(signedUpImmediate, isFalse);
        expect(controller.state.isAuthenticated, isFalse);
        expect(controller.state.errorMessage, isNull);
        expect(controller.state.infoMessage, contains('Verification link sent'));

        final signupReq = recorded.last;
        expect(
          signupReq.headers['apikey'],
          _testConfig.supabasePublishableKey,
        );
        expect(signupReq.headers.containsKey('Authorization'), isFalse);
        expect(
          signupReq.uri.queryParameters['redirect_to'],
          'https://larrbi.app/auth/callback',
        );

        // 2. Anti-enumeration duplicate email detection
        await expectLater(
          service.signUpWithEmail(
            fullName: 'Dup User',
            email: 'dup@gmail.com',
            password: 'SoundPassword99!',
          ),
          throwsA(
            isA<SkiftAuthException>()
                .having((e) => e.code, 'code', 'email_already_exists'),
          ),
        );

        // 2b. Dot-variation duplicate pre-check returns professional error (zero 'database' wording)
        await expectLater(
          service.signUpWithEmail(
            fullName: 'Dot Duplicate',
            email: 'j.o.h.n@gmail.com',
            password: 'SoundPassword99!',
          ),
          throwsA(
            isA<SkiftAuthException>()
                .having((e) => e.code, 'code', 'email_already_exists')
                .having(
                  (e) => e.message.toLowerCase(),
                  'no database keyword',
                  isNot(contains('database')),
                ),
          ),
        );

        // 2c. GoTrue 'Database error saving new user' is scrubbed into a clean professional message
        await expectLater(
          service.signUpWithEmail(
            fullName: 'Trigger User',
            email: 'triggerblock@gmail.com',
            password: 'SoundPassword99!',
          ),
          throwsA(
            isA<SkiftAuthException>().having(
              (e) => e.message.toLowerCase(),
              'no database keyword',
              isNot(contains('database')),
            ),
          ),
        );

        // 3. Sign in after verification -> AccountSyncMode.cloudSynced
        final signedIn = await controller.signInWithEmail(
          email: 'benz@gmail.com',
          password: 'SoundPassword99!',
        );
        expect(signedIn, isTrue);
        expect(controller.state.user?.syncMode, AccountSyncMode.cloudSynced);
        expect(controller.state.user?.isVerified, isTrue);
        expect(controller.state.session?.accessToken, 'user_jwt_initial_123');

        // 4. Update display name calls both /auth/v1/user and /rest/v1/profiles with user JWT
        final updated = await controller.updateDisplayName('Benz Studio');
        expect(updated, isTrue);
        expect(controller.state.user?.displayName, 'Benz Studio');
        final profilePatch =
            recorded.firstWhere((r) => r.uri.path.endsWith('/rest/v1/profiles'));
        expect(
          profilePatch.headers['Authorization'],
          'Bearer user_jwt_initial_123',
        );

        // 5. Expired cloud session auto-refreshes during hydrateSession()
        final vault = AuthVaultStore(storage);
        final expired = controller.state.session!.copyWith(
          expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        );
        await vault.saveSession(expired);
        final hydrated = await service.hydrateSession();
        expect(hydrated?.accessToken, 'user_jwt_refreshed_456');
        expect(hydrated?.refreshToken, 'refresh_tok_def');

        // 6. Password recovery uses https://larrbi.app/reset-password
        final resetOk = await controller.sendPasswordResetEmail(
          email: 'benz@gmail.com',
        );
        expect(resetOk, isTrue);
        expect(controller.state.infoMessage, contains('Password reset link sent'));
        final recoverReq =
            recorded.firstWhere((r) => r.uri.path.endsWith('/auth/v1/recover'));
        expect(
          recoverReq.uri.queryParameters['redirect_to'],
          'https://larrbi.app/reset-password',
        );

        // 7. Sign out calls /auth/v1/logout and clears session
        await controller.signOut();
        expect(controller.state.session, isNull);
        expect(
          recorded.any((r) => r.uri.path.endsWith('/auth/v1/logout')),
          isTrue,
        );
      },
    );
  });

  group('SkiftCloudSyncService', () {
    test('pushes local snapshot when remote is empty and pulls when remote is newer',
        () async {
      Map<String, dynamic>? storedRemoteRow;
      final dio = Dio()
        ..httpClientAdapter = _MockSupabaseAdapter((options) {
          expect(options.headers['apikey'], _testConfig.supabasePublishableKey);
          expect(options.headers['Authorization'], 'Bearer jwt_sync_user');

          if (options.method == 'GET') {
            return _MockSupabaseResponse(
              storedRemoteRow == null ? <dynamic>[] : <dynamic>[storedRemoteRow],
            );
          }
          if (options.method == 'POST') {
            final body = Map<String, dynamic>.from(options.data as Map);
            body['updated_at'] = '2026-12-10T12:00:00Z';
            storedRemoteRow = body;
            return _MockSupabaseResponse(<dynamic>[body]);
          }
          throw StateError('Unexpected sync call: ${options.method}');
        });

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_liked_tracks_v1': jsonEncode([
          {'id': 'track_1', 'title': 'Midnight Pulse'},
        ]),
      });

      final syncService = SkiftCloudSyncService(config: _testConfig, dio: dio);
      final session = AuthSession(
        user: SkiftUser(
          id: 'u-123',
          displayName: 'Benz Skift',
          email: 'benz@larrbi.app',
          provider: AuthProviderType.email,
          createdAt: DateTime.utc(2026, 12, 10),
          lastLoginAt: DateTime.utc(2026, 12, 10),
          syncMode: AccountSyncMode.cloudSynced,
        ),
        accessToken: 'jwt_sync_user',
        signedInAt: DateTime.utc(2026, 12, 10),
      );

      // First reconcile: remote empty -> pushes local up
      final pushRes = await syncService.reconcileOnSessionStart(session);
      expect(pushRes.synced, isTrue);
      expect(pushRes.direction, 'pushed');
      expect((storedRemoteRow?['liked_tracks'] as List).length, 1);

      // Simulate newer edit from https://larrbi.app web
      storedRemoteRow = <String, dynamic>{
        'user_id': 'u-123',
        'liked_tracks': [
          {'id': 'track_1', 'title': 'Midnight Pulse'},
          {'id': 'track_2', 'title': 'Web Synced Track'},
        ],
        'listening_history': <dynamic>[],
        'fx_presets': <dynamic>[],
        'radio_saved_stations': <dynamic>[],
        'radio_custom_streams': <dynamic>[],
        'lyrics_offsets': {'track_2': 150},
        'preferences': <String, dynamic>{},
        'device_source': 'web',
        'updated_at': '2026-12-10T13:30:00Z',
      };

      final pullRes = await syncService.reconcileOnSessionStart(session);
      expect(pullRes.synced, isTrue);
      expect(pullRes.direction, 'pulled');

      final prefs = await SharedPreferences.getInstance();
      final likedAfter =
          jsonDecode(prefs.getString('skift_liked_tracks_v1')!) as List;
      expect(likedAfter.length, 2);
      expect(likedAfter.last['id'], 'track_2');
    });

    test(
      'auto-syncs liked tracks, radio, lyrics offsets, recent searches, preferences, and user_playlists when logged in',
      () async {
        Map<String, dynamic>? syncedRow;
        final syncedPlaylists = <Map<String, dynamic>>[];

        final dio = Dio()
          ..httpClientAdapter = _MockSupabaseAdapter((options) {
            final path = options.uri.path;
            if (path.endsWith('/rest/v1/user_sync_state')) {
              if (options.method == 'GET') {
                return _MockSupabaseResponse(
                  syncedRow == null ? <dynamic>[] : <dynamic>[syncedRow],
                );
              }
              if (options.method == 'POST') {
                final body = Map<String, dynamic>.from(options.data as Map);
                body['updated_at'] = '2026-12-11T10:00:00Z';
                syncedRow = body;
                return _MockSupabaseResponse(<dynamic>[body]);
              }
            }
            if (path.endsWith('/rest/v1/user_playlists')) {
              if (options.method == 'GET') {
                return _MockSupabaseResponse(syncedPlaylists);
              }
              if (options.method == 'POST') {
                final rows = options.data as List;
                for (final r in rows) {
                  final map = Map<String, dynamic>.from(r as Map);
                  syncedPlaylists.removeWhere((e) => e['id'] == map['id']);
                  syncedPlaylists.add(map);
                }
                return const _MockSupabaseResponse(<dynamic>[], statusCode: 201);
              }
            }
            return const _MockSupabaseResponse(<dynamic>[]);
          });

        final syncService = SkiftCloudSyncService(config: _testConfig, dio: dio);
        final authService = SkiftAuthService(
          storage: InMemoryAuthStorage(),
          supabaseClient: SkiftSupabaseAuthClient(config: _testConfig, dio: dio),
        );
        final session = AuthSession(
          user: SkiftUser(
            id: 'u-auto-1',
            displayName: 'Auto Sync User',
            email: 'auto@gmail.com',
            provider: AuthProviderType.email,
            createdAt: DateTime.utc(2026, 12, 11),
            lastLoginAt: DateTime.utc(2026, 12, 11),
            syncMode: AccountSyncMode.cloudSynced,
            isVerified: true,
          ),
          accessToken: 'jwt_auto_valid',
          refreshToken: 'ref_auto_1',
          signedInAt: DateTime.utc(2026, 12, 11),
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        );

        final container = ProviderContainer(
          overrides: [
            authServiceProvider.overrideWithValue(authService),
            cloudSyncServiceProvider.overrideWithValue(syncService),
            authProvider.overrideWith(
              (ref) => AuthController(
                authService,
                cloudSync: syncService,
                onCloudStatePulled: () => reloadAllCloudSyncedProviders(ref),
                autoSyncDebounce: const Duration(milliseconds: 20),
                initialSession: session,
                autoHydrate: false,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        // 1. Like a music track -> automatically persisted AND synced to cloud
        const track = MediaTrack(
          id: 'ytm_abc12345678',
          title: 'Starlight Drive',
          artist: 'Neon Pulse',
          provider: TrackProvider.ytmusic,
          videoId: 'abc12345678',
        );
        await container
            .read(listeningTasteProvider.notifier)
            .toggleLikedTrack(track, true);
        expect(container.read(favoriteTrackIdsProvider), contains(track.id));

        // 2. Save a radio station, lyrics offset, recent search, and theme preference
        await container.read(radioVaultProvider.notifier).toggleSaved(
              RadioStation(
                uuid: 'rad-1',
                name: 'Chill Synth FM',
                streamUrl: 'https://stream.example.com/synth.mp3',
                country: 'PH',
              ),
            );
        await container
            .read(lyricsOffsetMapProvider.notifier)
            .setOffset(track.id, 350);
        await container
            .read(recentSearchesProvider.notifier)
            .addQuery('neon pulse');
        await container
            .read(themeModeProvider.notifier)
            .setThemeMode(ThemeMode.light);

        // 3. Seed a local playlist and trigger playlist dirty auto-sync
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'skift_spotify_synced_playlists_v1',
          jsonEncode({
            'playlists': [
              {
                'id': 'pl_night_drive',
                'name': 'Night Drive',
                'description': 'Late night synth',
                'imageUrl': 'https://img.example.com/cover.jpg',
                'tracks': [track.toJson()],
              },
            ],
          }),
        );
        container
            .read(authProvider.notifier)
            .scheduleAutoSync(playlistsChanged: true);

        // Wait for debounced auto-sync to complete
        await Future<void>.delayed(const Duration(milliseconds: 120));
        await container.read(authProvider.notifier).flushPendingAutoSync();

        expect(syncedRow, isNotNull);
        expect((syncedRow!['liked_tracks'] as List).length, 1);
        expect(
          (syncedRow!['liked_tracks'] as List).first['trackId'],
          track.id,
        );
        expect((syncedRow!['radio_saved_stations'] as List).length, 1);
        expect((syncedRow!['lyrics_offsets'] as Map)[track.id], 350);
        final syncedPrefs = syncedRow!['preferences'] as Map<String, dynamic>;
        expect(syncedPrefs['recent_searches'], contains('neon pulse'));
        expect(syncedPrefs['theme_mode'], 'light');

        expect(syncedPlaylists.length, 1);
        expect(syncedPlaylists.first['id'], 'pl_night_drive');
        expect(syncedPlaylists.first['user_id'], 'u-auto-1');
      },
    );

    test(
      'refreshes expired Supabase JWT automatically on manual sync and retries after 401',
      () async {
        var refreshCount = 0;
        var postAttempts = 0;
        Map<String, dynamic>? savedRow;

        final dio = Dio()
          ..httpClientAdapter = _MockSupabaseAdapter((options) {
            final path = options.uri.path;
            final grant = options.uri.queryParameters['grant_type'];
            if (path.endsWith('/auth/v1/token') && grant == 'refresh_token') {
              refreshCount++;
              return const _MockSupabaseResponse({
                'access_token': 'jwt_fresh_999',
                'refresh_token': 'ref_fresh_999',
                'expires_in': 3600,
                'user': {
                  'id': 'u-exp-1',
                  'email': 'exp@gmail.com',
                  'email_confirmed_at': '2026-12-10T10:00:00Z',
                  'user_metadata': {'display_name': 'Expired Tester'},
                },
              });
            }
            if (path.endsWith('/rest/v1/user_sync_state') &&
                options.method == 'POST') {
              postAttempts++;
              if (options.headers['Authorization'] != 'Bearer jwt_fresh_999') {
                return const _MockSupabaseResponse(
                  {'message': 'JWT expired'},
                  statusCode: 401,
                );
              }
              final body = Map<String, dynamic>.from(options.data as Map);
              body['updated_at'] = '2026-12-11T11:00:00Z';
              savedRow = body;
              return _MockSupabaseResponse(<dynamic>[body]);
            }
            return const _MockSupabaseResponse(<dynamic>[]);
          });

        SharedPreferences.setMockInitialValues(<String, Object>{
          'skift_liked_tracks_v1': jsonEncode([
            {
              'trackId': 'ytm_manual_1',
              'title': 'Midnight City',
              'artist': 'M83',
              'playedAtMs': 1700000000000,
              'provider': 'ytmusic',
            },
          ]),
        });

        final syncService = SkiftCloudSyncService(config: _testConfig, dio: dio);
        final authService = SkiftAuthService(
          storage: InMemoryAuthStorage(),
          supabaseClient: SkiftSupabaseAuthClient(config: _testConfig, dio: dio),
        );
        final expiredSession = AuthSession(
          user: SkiftUser(
            id: 'u-exp-1',
            displayName: 'Expired Tester',
            email: 'exp@gmail.com',
            provider: AuthProviderType.email,
            createdAt: DateTime.utc(2026, 12, 10),
            lastLoginAt: DateTime.utc(2026, 12, 10),
            syncMode: AccountSyncMode.cloudSynced,
            isVerified: true,
          ),
          accessToken: 'jwt_stale_old',
          refreshToken: 'ref_old_1',
          signedInAt: DateTime.utc(2026, 12, 10),
          // Expired 10 minutes ago
          expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 10)),
        );

        final controller = AuthController(
          authService,
          cloudSync: syncService,
          initialSession: expiredSession,
          autoHydrate: false,
        );
        addTearDown(controller.dispose);

        final res = await controller.syncCloudNow();
        expect(res.synced, isTrue);
        expect(res.direction, 'pushed');
        expect(refreshCount, 1);
        expect(postAttempts, 1);
        expect(controller.state.session?.accessToken, 'jwt_fresh_999');
        expect((savedRow?['liked_tracks'] as List).length, 1);
      },
    );

    test(
      'merges unsynced local likes with newer cloud likes and reloads live providers on pull',
      () async {
        Map<String, dynamic> remoteRow = <String, dynamic>{
          'user_id': 'u-merge-1',
          'liked_tracks': [
            {
              'trackId': 'ytm_web_track',
              'title': 'Web Liked Song',
              'artist': 'Web Artist',
              'playedAtMs': 1700000000001,
              'provider': 'ytmusic',
            },
          ],
          'listening_history': <dynamic>[],
          'fx_presets': <dynamic>[],
          'active_autoeq': null,
          'radio_saved_stations': <dynamic>[],
          'radio_custom_streams': <dynamic>[],
          'lyrics_offsets': <String, dynamic>{'ytm_web_track': 200},
          'preferences': <String, dynamic>{
            'recent_searches': ['web search'],
          },
          'device_source': 'web',
          'updated_at': '2026-12-11T12:00:00Z',
        };

        final dio = Dio()
          ..httpClientAdapter = _MockSupabaseAdapter((options) {
            final path = options.uri.path;
            if (path.endsWith('/rest/v1/user_sync_state')) {
              if (options.method == 'GET') {
                return _MockSupabaseResponse(<dynamic>[remoteRow]);
              }
              if (options.method == 'POST') {
                final body = Map<String, dynamic>.from(options.data as Map);
                body['updated_at'] = '2026-12-11T12:05:00Z';
                remoteRow = body;
                return _MockSupabaseResponse(<dynamic>[body]);
              }
            }
            if (path.endsWith('/rest/v1/user_playlists')) {
              return const _MockSupabaseResponse(<dynamic>[]);
            }
            return const _MockSupabaseResponse(<dynamic>[]);
          });

        // Pre-login local liked track (no prior cloud sync timestamp yet)
        SharedPreferences.setMockInitialValues(<String, Object>{
          'skift_liked_tracks_v1': jsonEncode([
            {
              'trackId': 'ytm_local_track',
              'title': 'App Liked Song',
              'artist': 'App Artist',
              'playedAtMs': 1700000000002,
              'provider': 'ytmusic',
            },
          ]),
          'skift_cloud_sync_dirty_v1': true,
        });

        final syncService = SkiftCloudSyncService(config: _testConfig, dio: dio);
        final authService = SkiftAuthService(
          storage: InMemoryAuthStorage(),
          supabaseClient: SkiftSupabaseAuthClient(config: _testConfig, dio: dio),
        );
        final session = AuthSession(
          user: SkiftUser(
            id: 'u-merge-1',
            displayName: 'Merge User',
            email: 'merge@gmail.com',
            provider: AuthProviderType.email,
            createdAt: DateTime.utc(2026, 12, 11),
            lastLoginAt: DateTime.utc(2026, 12, 11),
            syncMode: AccountSyncMode.cloudSynced,
            isVerified: true,
          ),
          accessToken: 'jwt_merge_1',
          signedInAt: DateTime.utc(2026, 12, 11),
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        );

        final container = ProviderContainer(
          overrides: [
            authServiceProvider.overrideWithValue(authService),
            cloudSyncServiceProvider.overrideWithValue(syncService),
            authProvider.overrideWith(
              (ref) => AuthController(
                authService,
                cloudSync: syncService,
                onCloudStatePulled: () => reloadAllCloudSyncedProviders(ref),
                initialSession: session,
                autoHydrate: false,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        // Reconcile merges local + remote and reloads live Riverpod providers
        final res =
            await container.read(authProvider.notifier).reconcileCloudOnResume();
        expect(res.synced, isTrue);
        expect(res.direction, 'merged');

        final likedIds = container
            .read(listeningTasteProvider)
            .likedTracks
            .map((e) => e.trackId)
            .toSet();
        expect(likedIds, containsAll(<String>['ytm_local_track', 'ytm_web_track']));
        expect(
          container.read(favoriteTrackIdsProvider),
          containsAll(<String>['ytm_local_track', 'ytm_web_track']),
        );
        expect(
          container.read(lyricsOffsetMapProvider)['ytm_web_track'],
          200,
        );
        expect(
          container.read(recentSearchesProvider),
          contains('web search'),
        );
        // Remote cloud row also received the merged union of both tracks
        expect((remoteRow['liked_tracks'] as List).length, 2);

        // Explicit pull when remote removes a track clears it in live providers
        remoteRow = <String, dynamic>{
          ...remoteRow,
          'liked_tracks': <dynamic>[
            {
              'trackId': 'ytm_web_track',
              'title': 'Web Liked Song',
              'artist': 'Web Artist',
              'playedAtMs': 1700000000001,
              'provider': 'ytmusic',
            },
          ],
          'updated_at': '2026-12-11T12:15:00Z',
        };
        final pullRes = await container.read(authProvider.notifier).pullCloudNow();
        expect(pullRes.synced, isTrue);
        expect(pullRes.direction, 'pulled');
        expect(
          container
              .read(listeningTasteProvider)
              .likedTracks
              .map((e) => e.trackId)
              .toList(),
          ['ytm_web_track'],
        );
        expect(container.read(favoriteTrackIdsProvider), {'ytm_web_track'});
      },
    );
  });

  group('AuthScreen cloud forgot-password dialog', () {
    testWidgets('shows Send reset link in cloud mode and hides local password field',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var recoverCalled = false;
      final dio = Dio()
        ..httpClientAdapter = _MockSupabaseAdapter((options) {
          if (options.uri.path.endsWith('/auth/v1/recover')) {
            recoverCalled = true;
            return const _MockSupabaseResponse(<String, dynamic>{});
          }
          return const _MockSupabaseResponse(<String, dynamic>{});
        });

      final service = SkiftAuthService(
        storage: InMemoryAuthStorage(),
        supabaseClient: SkiftSupabaseAuthClient(config: _testConfig, dio: dio),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(service),
            authProvider.overrideWith(
              (ref) => AuthController(service, autoHydrate: false),
            ),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const AuthScreen(initialMode: AuthMode.signIn),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final forgotFinder = find.text('Forgot password?');
      await tester.ensureVisible(forgotFinder);
      await tester.tap(forgotFinder);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('reset_email_field')), findsOneWidget);
      expect(find.byKey(const Key('reset_password_field')), findsNothing);
      expect(find.text('Send reset link'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('reset_email_field')),
        'benz@larrbi.app',
      );
      await tester.tap(find.byKey(const Key('reset_submit_button')));
      await tester.pump(const Duration(milliseconds: 300));

      expect(recoverCalled, isTrue);
    });
  });

  group('Supabase Facebook OAuth PKCE', () {
    test('buildOAuthAuthorizeUri formats Supabase PKCE authorize URL', () {
      final client = SkiftSupabaseAuthClient(config: _testConfig);
      final uri = client.buildOAuthAuthorizeUri(
        provider: AuthProviderType.facebook,
        redirectTo: 'skift://auth/facebook',
        codeChallenge: 'test_challenge_123',
        scopes: 'email,public_profile',
      );

      expect(uri.scheme, 'https');
      expect(uri.host, 'kwqpefvsiyakkuirpvtn.supabase.co');
      expect(uri.path, '/auth/v1/authorize');
      expect(uri.queryParameters['provider'], 'facebook');
      expect(uri.queryParameters['redirect_to'], 'skift://auth/facebook');
      expect(uri.queryParameters['code_challenge'], 'test_challenge_123');
      expect(uri.queryParameters['code_challenge_method'], 's256');
      expect(uri.queryParameters['scopes'], 'email,public_profile');
    });

    test('signInWithSocial(facebook) completes Supabase PKCE exchange and syncs session', () async {
      Uri? launchedAuthorizeUri;
      Map<String, dynamic>? tokenBody;
      Map<String, dynamic>? tokenQuery;

      final dio = Dio()
        ..httpClientAdapter = _MockSupabaseAdapter((options) {
          if (options.uri.path.endsWith('/auth/v1/token')) {
            tokenQuery = Map<String, dynamic>.from(options.uri.queryParameters);
            tokenBody = Map<String, dynamic>.from(options.data as Map);
            return const _MockSupabaseResponse(<String, dynamic>{
              'access_token': 'sb_fb_access_jwt',
              'refresh_token': 'sb_fb_refresh_tok',
              'expires_in': 3600,
              'user': {
                'id': '00000000-0000-0000-0000-00000000fb01',
                'email': 'benz.fb@example.com',
                'email_confirmed_at': '2026-12-13T12:00:00Z',
                'user_metadata': {
                  'full_name': 'Benz Skift',
                  'avatar_url': 'https://graph.facebook.com/v19.0/123/picture',
                },
              },
            });
          }
          return const _MockSupabaseResponse(<String, dynamic>{});
        });

      final socialOAuth = SocialOAuthService(
        launcher: ({required String url, required String callbackUrlScheme}) async {
          launchedAuthorizeUri = Uri.parse(url);
          final redirectTo = launchedAuthorizeUri!.queryParameters['redirect_to']!;
          return '$redirectTo?code=sb_pkce_code_999';
        },
      );

      final storage = InMemoryAuthStorage();
      final service = SkiftAuthService(
        storage: storage,
        socialOAuth: socialOAuth,
        supabaseClient: SkiftSupabaseAuthClient(
          config: _testConfig.copyWith(authBridgeUrl: ''),
          dio: dio,
        ),
      );

      final session = await service.signInWithSocial(AuthProviderType.facebook);

      expect(launchedAuthorizeUri, isNotNull);
      expect(launchedAuthorizeUri!.path, '/auth/v1/authorize');
      expect(launchedAuthorizeUri!.queryParameters['provider'], 'facebook');
      expect(launchedAuthorizeUri!.queryParameters['code_challenge_method'], 's256');
      expect(tokenQuery?['grant_type'], 'pkce');
      expect(tokenBody?['auth_code'], 'sb_pkce_code_999');
      expect((tokenBody?['code_verifier'] as String?)?.isNotEmpty, isTrue);

      expect(session.user.provider, AuthProviderType.facebook);
      expect(session.user.syncMode, AccountSyncMode.cloudSynced);
      expect(session.user.displayName, 'Benz Skift');
      expect(session.user.email, 'benz.fb@example.com');
      expect(session.user.avatarUrl, 'https://graph.facebook.com/v19.0/123/picture');
      expect(session.accessToken, 'sb_fb_access_jwt');
      expect(session.refreshToken, 'sb_fb_refresh_tok');

      final persisted = await AuthVaultStore(storage).loadSession();
      expect(persisted?.user.id, '00000000-0000-0000-0000-00000000fb01');
    });

    test('signInWithSocial(facebook) maps access_denied callback to cancellation', () async {
      var tokenCalled = false;
      final dio = Dio()
        ..httpClientAdapter = _MockSupabaseAdapter((options) {
          tokenCalled = true;
          return const _MockSupabaseResponse(<String, dynamic>{});
        });

      final socialOAuth = SocialOAuthService(
        launcher: ({required String url, required String callbackUrlScheme}) async {
          final redirectTo = Uri.parse(url).queryParameters['redirect_to']!;
          return '$redirectTo?error=access_denied&error_description=User+cancelled';
        },
      );

      final service = SkiftAuthService(
        storage: InMemoryAuthStorage(),
        socialOAuth: socialOAuth,
        supabaseClient: SkiftSupabaseAuthClient(
          config: _testConfig.copyWith(authBridgeUrl: ''),
          dio: dio,
        ),
      );

      await expectLater(
        () => service.signInWithSocial(AuthProviderType.facebook),
        throwsA(
          isA<SkiftAuthException>()
              .having((e) => e.isCancelled, 'isCancelled', isTrue)
              .having((e) => e.code, 'code', 'access_denied'),
        ),
      );
      expect(tokenCalled, isFalse);
    });

    test('signInWithSocial(facebook) uses auth.skiftmusic.cv bridge by default and hides supabase.co', () async {
      Uri? launchedUri;
      Map<String, dynamic>? verifyBody;

      final dio = Dio()
        ..httpClientAdapter = _MockSupabaseAdapter((options) {
          if (options.uri.path.endsWith('/auth/v1/verify')) {
            verifyBody = Map<String, dynamic>.from(options.data as Map);
            return const _MockSupabaseResponse(<String, dynamic>{
              'access_token': 'sb_bridge_jwt',
              'refresh_token': 'sb_bridge_refresh',
              'expires_in': 3600,
              'user': {
                'id': '00000000-0000-0000-0000-00000000fb02',
                'email': 'bridge.fb@example.com',
                'email_confirmed_at': '2026-12-13T13:00:00Z',
                'user_metadata': {
                  'full_name': 'Bridge User',
                  'avatar_url': 'https://graph.facebook.com/v19.0/456/picture',
                },
              },
            });
          }
          return const _MockSupabaseResponse(<String, dynamic>{});
        });

      final socialOAuth = SocialOAuthService(
        launcher: ({required String url, required String callbackUrlScheme}) async {
          launchedUri = Uri.parse(url);
          final redirectTo = launchedUri!.queryParameters['redirect_to']!;
          final state = launchedUri!.queryParameters['state']!;
          return '$redirectTo?token_hash=hashed_tok_xyz&state=$state&fb_name=Bridge+User';
        },
      );

      final service = SkiftAuthService(
        storage: InMemoryAuthStorage(),
        socialOAuth: socialOAuth,
        supabaseClient: SkiftSupabaseAuthClient(config: _testConfig, dio: dio),
      );

      final session = await service.signInWithSocial(AuthProviderType.facebook);

      expect(launchedUri, isNotNull);
      expect(launchedUri!.host, 'auth.skiftmusic.cv');
      expect(launchedUri!.path, '/auth/facebook/start');
      expect(launchedUri.toString(), isNot(contains('supabase.co')));
      expect(verifyBody?['type'], 'magiclink');
      expect(verifyBody?['token_hash'], 'hashed_tok_xyz');
      expect(session.user.provider, AuthProviderType.facebook);
      expect(session.user.syncMode, AccountSyncMode.cloudSynced);
      expect(session.accessToken, 'sb_bridge_jwt');
    });

    test('signInWithSocial(facebook) triggers password confirmation link flow when email exists', () async {
      Map<String, dynamic>? linkBody;
      final dio = Dio()
        ..httpClientAdapter = _MockSupabaseAdapter((options) {
          if (options.uri.path.endsWith('/auth/facebook/link')) {
            linkBody = Map<String, dynamic>.from(options.data as Map);
            return const _MockSupabaseResponse(<String, dynamic>{
              'access_token': 'sb_linked_jwt',
              'refresh_token': 'sb_linked_refresh',
              'expires_in': 3600,
              'user': {
                'id': '00000000-0000-0000-0000-00000000fb09',
                'email': 'existing@gmail.com',
                'email_confirmed_at': '2026-12-13T10:00:00Z',
                'user_metadata': {
                  'full_name': 'Existing User',
                  'facebook_id': '998877',
                },
              },
            });
          }
          return const _MockSupabaseResponse(<String, dynamic>{});
        });

      final socialOAuth = SocialOAuthService(
        launcher: ({required String url, required String callbackUrlScheme}) async {
          final uri = Uri.parse(url);
          final redirectTo = uri.queryParameters['redirect_to']!;
          final state = uri.queryParameters['state']!;
          return '$redirectTo?link_required=1&link_token=signed_link_tok&email=existing%40gmail.com&fb_name=Existing+User&state=$state';
        },
      );

      final service = SkiftAuthService(
        storage: InMemoryAuthStorage(),
        socialOAuth: socialOAuth,
        supabaseClient: SkiftSupabaseAuthClient(config: _testConfig, dio: dio),
      );

      PendingFacebookLink? capturedLink;
      try {
        await service.signInWithSocial(AuthProviderType.facebook);
      } on FacebookAccountLinkRequiredException catch (e) {
        capturedLink = e.pendingLink;
      }

      expect(capturedLink, isNotNull);
      expect(capturedLink!.email, 'existing@gmail.com');
      expect(capturedLink.linkToken, 'signed_link_tok');

      final linkedSession = await service.confirmFacebookAccountLink(
        pendingLink: capturedLink,
        password: 'MySkiftPassword123',
      );

      expect(linkBody?['link_token'], 'signed_link_tok');
      expect(linkBody?['password'], 'MySkiftPassword123');
      expect(linkedSession.accessToken, 'sb_linked_jwt');
      expect(linkedSession.user.provider, AuthProviderType.facebook);
      expect(linkedSession.user.syncMode, AccountSyncMode.cloudSynced);
    });

    test('signInWithSocial(google) uses auth.skiftmusic.cv bridge by default and hides supabase.co', () async {
      Uri? launchedUri;
      String? savedPreset;
      Map<String, dynamic>? verifyBody;

      final dio = Dio()
        ..httpClientAdapter = _MockSupabaseAdapter((options) {
          if (options.method == 'PUT' && options.uri.path.endsWith('/auth/v1/user')) {
            savedPreset = options.data['data']['larrbi_avatar'] as String?;
          }
          if (options.uri.path.endsWith('/auth/v1/verify')) {
            verifyBody = Map<String, dynamic>.from(options.data as Map);
            return _MockSupabaseResponse(<String, dynamic>{
              'access_token': 'sb_google_bridge_jwt',
              'refresh_token': 'sb_google_bridge_refresh',
              'expires_in': 3600,
              'user': {
                'id': '00000000-0000-0000-0000-00000000g001',
                'email': 'bridge.google@gmail.com',
                'email_confirmed_at': '2026-12-15T02:00:00Z',
                'user_metadata': {
                  'full_name': 'Google Bridge User',
                  'larrbi_avatar': savedPreset,
                  'avatar_url': 'https://lh3.googleusercontent.com/a/avatar',
                  'auth_provider': 'google',
                },
              },
            });
          }
          return const _MockSupabaseResponse(<String, dynamic>{});
        });

      final socialOAuth = SocialOAuthService(
        launcher: ({required String url, required String callbackUrlScheme}) async {
          launchedUri = Uri.parse(url);
          final redirectTo = launchedUri!.queryParameters['redirect_to']!;
          final state = launchedUri!.queryParameters['state']!;
          return '$redirectTo?token_hash=google_hashed_tok&state=$state&user_name=Google+Bridge+User&user_avatar=https%3A%2F%2Flh3.googleusercontent.com%2Fa%2Favatar';
        },
      );

      final service = SkiftAuthService(
        storage: InMemoryAuthStorage(),
        socialOAuth: socialOAuth,
        supabaseClient: SkiftSupabaseAuthClient(config: _testConfig, dio: dio),
      );

      final session = await service.signInWithSocial(AuthProviderType.google);

      expect(launchedUri, isNotNull);
      expect(launchedUri!.host, 'auth.skiftmusic.cv');
      expect(launchedUri!.path, '/auth/google/start');
      expect(launchedUri.toString(), isNot(contains('supabase.co')));
      expect(verifyBody?['type'], 'magiclink');
      expect(verifyBody?['token_hash'], 'google_hashed_tok');
      expect(session.user.provider, AuthProviderType.google);
      expect(session.user.syncMode, AccountSyncMode.cloudSynced);
      expect(session.user.avatarUrl, 'https://lh3.googleusercontent.com/a/avatar');
      expect(session.accessToken, 'sb_google_bridge_jwt');

      const preset = 'larrbi-avatar://02_disco_blob';
      await service.updateAvatarUrl(session, preset);
      expect(savedPreset, preset);
      final next = await service.signInWithSocial(AuthProviderType.google);
      expect(next.user.avatarUrl, preset);
    });

    test('signInWithSocial(google) falls back to Supabase PKCE when auth bridge is unset', () async {
      Uri? launchedAuthorizeUri;
      Map<String, dynamic>? pkceBody;

      final dio = Dio()
        ..httpClientAdapter = _MockSupabaseAdapter((options) {
          if (options.uri.path.endsWith('/auth/v1/token') &&
              options.uri.queryParameters['grant_type'] == 'pkce') {
            pkceBody = Map<String, dynamic>.from(options.data as Map);
            return const _MockSupabaseResponse(<String, dynamic>{
              'access_token': 'sb_google_pkce_jwt',
              'refresh_token': 'sb_google_pkce_refresh',
              'expires_in': 3600,
              'user': {
                'id': '00000000-0000-0000-0000-00000000g002',
                'email': 'pkce.google@gmail.com',
                'email_confirmed_at': '2026-12-15T02:00:00Z',
                'user_metadata': {
                  'full_name': 'Google PKCE User',
                  'picture': 'https://lh3.googleusercontent.com/a/pkce',
                },
              },
            });
          }
          return const _MockSupabaseResponse(<String, dynamic>{});
        });

      final socialOAuth = SocialOAuthService(
        launcher: ({required String url, required String callbackUrlScheme}) async {
          launchedAuthorizeUri = Uri.parse(url);
          final redirectTo = launchedAuthorizeUri!.queryParameters['redirect_to']!;
          return '$redirectTo?code=google_pkce_code_789';
        },
      );

      final service = SkiftAuthService(
        storage: InMemoryAuthStorage(),
        socialOAuth: socialOAuth,
        supabaseClient: SkiftSupabaseAuthClient(
          config: _testConfig.copyWith(authBridgeUrl: ''),
          dio: dio,
        ),
      );

      final session = await service.signInWithSocial(AuthProviderType.google);

      expect(launchedAuthorizeUri, isNotNull);
      expect(launchedAuthorizeUri!.queryParameters['provider'], 'google');
      expect(launchedAuthorizeUri!.queryParameters['scopes'], 'openid email profile');
      expect(pkceBody?['auth_code'], 'google_pkce_code_789');
      expect(session.user.provider, AuthProviderType.google);
      expect(session.user.syncMode, AccountSyncMode.cloudSynced);
      expect(session.accessToken, 'sb_google_pkce_jwt');
    });
  });
}
