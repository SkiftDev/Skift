import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/integrations/discord_oauth_service.dart';
import 'package:skift_app/core/integrations/discord_rpc_service.dart';
import 'package:skift_app/core/models/media_track.dart';

void main() {
  group('DiscordOAuthService', () {
    test('builds S256 PKCE authorize URI with Social SDK scope', () {
      final oauth = DiscordOAuthService(
        clientId: '1587715210075045891',
        redirectUri: 'skift://auth/discord',
        callbackUrlScheme: 'skift',
      );
      final uri = oauth.buildAuthorizeUri(
        codeChallenge: 'test_challenge',
        state: 'test_state',
      );
      expect(uri.host, 'discord.com');
      expect(uri.path, '/oauth2/authorize');
      expect(uri.queryParameters['client_id'], '1587715210075045891');
      expect(uri.queryParameters['response_type'], 'code');
      expect(uri.queryParameters['redirect_uri'], 'skift://auth/discord');
      expect(uri.queryParameters['scope'], 'openid sdk.social_layer_presence');
      expect(uri.queryParameters['code_challenge_method'], 'S256');
      expect(uri.queryParameters['code_challenge'], 'test_challenge');
      expect(uri.queryParameters['state'], 'test_state');
      expect(uri.queryParameters['prompt'], 'consent');
    });

    test('completes PKCE signIn, refresh rotation, and invalid_grant handling',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      String? capturedVerifier;
      String? capturedAuthHeader;

      server.listen((req) async {
        final bodyStr = await utf8.decoder.bind(req).join();
        if (req.uri.path == '/oauth2/token') {
          final params = Uri.splitQueryString(bodyStr);
          if (params['grant_type'] == 'authorization_code') {
            capturedVerifier = params['code_verifier'];
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, dynamic>{
                  'access_token': 'acc_1',
                  'refresh_token': 'ref_1',
                  'expires_in': 3600,
                  'scope': 'openid sdk.social_layer_presence',
                  'token_type': 'Bearer',
                }),
              );
          } else if (params['grant_type'] == 'refresh_token' &&
              params['refresh_token'] == 'ref_1') {
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, dynamic>{
                  'access_token': 'acc_2',
                  'refresh_token': 'ref_2',
                  'expires_in': 3600,
                  'token_type': 'Bearer',
                }),
              );
          } else {
            req.response
              ..statusCode = 400
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, dynamic>{
                  'error': 'invalid_grant',
                  'error_description': 'Invalid refresh token',
                }),
              );
          }
        } else if (req.uri.path == '/users/@me') {
          capturedAuthHeader = req.headers.value('authorization');
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode(<String, dynamic>{
                'id': '42',
                'username': 'skift_user',
                'global_name': 'Skift Listener',
                'avatar': 'abc123',
              }),
            );
        }
        await req.response.close();
      });

      final base = 'http://127.0.0.1:${server.port}';
      final oauth = DiscordOAuthService(
        clientId: '1587715210075045891',
        redirectUri: 'skift://auth/discord',
        callbackUrlScheme: 'skift',
        tokenUrl: '$base/oauth2/token',
        userInfoUrl: '$base/users/@me',
        launcher: ({required url, required callbackUrlScheme}) async {
          final authUri = Uri.parse(url);
          final state = authUri.queryParameters['state']!;
          return 'skift://auth/discord?code=code_123&state=$state';
        },
      );

      final result = await oauth.signIn();
      expect(result.tokens.accessToken, 'acc_1');
      expect(result.tokens.refreshToken, 'ref_1');
      expect(result.user?.displayName, 'Skift Listener');
      expect(capturedVerifier, isNotNull);
      expect(capturedVerifier!.length, greaterThanOrEqualTo(43));
      expect(capturedAuthHeader, 'Bearer acc_1');

      final refreshed = await oauth.refreshAccessToken('ref_1');
      expect(refreshed.accessToken, 'acc_2');
      expect(refreshed.refreshToken, 'ref_2');

      expect(
        () => oauth.refreshAccessToken('bad_refresh'),
        throwsA(
          isA<DiscordOAuthException>()
              .having((e) => e.isInvalidGrant, 'isInvalidGrant', isTrue),
        ),
      );
    });

    test('normalizes external-asset paths to mp: format', () {
      expect(
        DiscordOAuthService.normalizeExternalAssetPath('external/abc/cover.jpg'),
        'mp:external/abc/cover.jpg',
      );
      expect(
        DiscordOAuthService.normalizeExternalAssetPath('mp:external/abc/cover.jpg'),
        'mp:external/abc/cover.jpg',
      );
      expect(
        DiscordOAuthService.normalizeExternalAssetPath('https://example.com/a.jpg'),
        isNull,
      );
    });
  });

  group('DiscordRpcService OAuth2 Bearer Gateway', () {
    test('identifies with Bearer token, intents 0, and refreshes on 4004',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      final receivedIdentifies = <Map<String, dynamic>>[];
      final receivedPresences = <Map<String, dynamic>>[];
      final connectedCompleter = Completer<void>();
      var connectionCount = 0;

      server.listen((req) async {
        final ws = await WebSocketTransformer.upgrade(req);
        connectionCount += 1;
        final connId = connectionCount;
        ws.add(
          jsonEncode(<String, dynamic>{
            'op': 10,
            'd': <String, dynamic>{'heartbeat_interval': 45000},
          }),
        );
        ws.listen((raw) {
          final frame = jsonDecode(raw as String) as Map<String, dynamic>;
          final op = frame['op'] as int;
          if (op == 2) {
            final d = frame['d'] as Map<String, dynamic>;
            receivedIdentifies.add(d);
            if (connId == 1) {
              // Simulate expired Bearer token -> 4004
              ws.close(4004, 'Authentication failed');
            } else {
              ws.add(
                jsonEncode(<String, dynamic>{
                  'op': 0,
                  't': 'READY',
                  's': 1,
                  'd': <String, dynamic>{
                    'user': <String, dynamic>{'global_name': 'Skift OAuth User'},
                  },
                }),
              );
            }
          } else if (op == 3) {
            receivedPresences.add(frame['d'] as Map<String, dynamic>);
            if (!connectedCompleter.isCompleted) {
              connectedCompleter.complete();
            }
          }
        });
      });

      final statuses = <DiscordRpcStatus>[];
      String? readyUser;
      final rpc = DiscordRpcService(
        gatewayUrl: 'ws://127.0.0.1:${server.port}/?v=10&encoding=json',
        onStatusChanged: (status, {username, error}) {
          statuses.add(status);
          if (username != null) readyUser = username;
        },
      );
      addTearDown(rpc.disconnect);

      await rpc.connect(
        'stale_token',
        useOAuthBearer: true,
        applicationId: '1587715210075045891',
        onRefreshToken: (failed) async {
          expect(failed, 'stale_token');
          return const DiscordOAuthRefreshed('fresh_token');
        },
      );

      rpc.updatePresence(
        track: const MediaTrack(
          id: 't1',
          title: 'Night Drive',
          artist: 'Synth',
          album: 'Neon',
          provider: TrackProvider.ytmusic,
          durationSec: 200,
        ),
        isPlaying: true,
        position: const Duration(seconds: 10),
        duration: const Duration(seconds: 200),
        showTimestamps: true,
        showWhenPaused: false,
        largeImage: 'mp:external/cover.jpg',
        force: true,
      );
      await connectedCompleter.future.timeout(const Duration(seconds: 5));

      expect(receivedIdentifies.length, 2);
      expect(receivedIdentifies[0]['token'], 'Bearer stale_token');
      expect(receivedIdentifies[0]['intents'], 0);
      expect(
        (receivedIdentifies[0]['properties'] as Map)['device'],
        '1587715210075045891',
      );
      expect(receivedIdentifies[1]['token'], 'Bearer fresh_token');
      expect(readyUser, 'Skift OAuth User');
      expect(statuses, contains(DiscordRpcStatus.connected));

      final lastActivity =
          (receivedPresences.last['activities'] as List).single as Map;
      expect(lastActivity['application_id'], '1587715210075045891');
      expect(
        (lastActivity['assets'] as Map)['large_image'],
        'mp:external/cover.jpg',
      );
    });
  });
}
