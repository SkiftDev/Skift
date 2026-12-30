import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/auth/auth_models.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/cloud/skift_cloud_sync_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/stats/listening_journal.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyCloudAdapter implements HttpClientAdapter {
  int upsertCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method.toUpperCase() == 'POST' ||
        options.method.toUpperCase() == 'PATCH' ||
        options.method.toUpperCase() == 'PUT') {
      upsertCalls++;
    }
    final bytes = utf8.encode(jsonEncode(<dynamic>[]));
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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'Signing out wipes Account A local user data and triggers provider reload so Account B starts clean',
    () async {
      final storage = InMemoryAuthStorage();
      final authService = SkiftAuthService(storage: storage);
      final cloudSync = SkiftCloudSyncService(
        config: SkiftAppConfig.initial(),
      );
      var reloadCount = 0;
      final ctrl = AuthController(
        authService,
        cloudSync: cloudSync,
        onCloudStatePulled: () async {
          reloadCount++;
        },
        autoHydrate: false,
      );
      addTearDown(ctrl.dispose);

      // Account A signs up and populates local data
      final okA = await ctrl.signUpWithEmail(
        fullName: 'Alice One',
        firstName: 'Alice',
        lastName: 'One',
        email: 'alice.one@gmail.com',
        password: 'SkiftPassword!2026',
      );
      expect(okA, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 25));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'skift_liked_tracks_v1',
        jsonEncode([
          {'trackId': 't1', 'title': 'Alice Track', 'artist': 'Artist A'},
        ]),
      );
      await prefs.setStringList('skift_recent_searches_v1', ['alice query']);
      await prefs.setString('skift_last_played_track_v1', '{"id":"t1"}');
      await prefs.setBool('skift_minimal_color_scheme_v1', false);
      final personal = PersonalLibraryController(ctrl.state.user!.id);
      addTearDown(personal.dispose);
      await personal.toggleMark('t1', 's.0.5000.1');
      expect(personal.state.marks, isNotEmpty);

      // Account A signs out -> local data wiped & providers reloaded
      await ctrl.signOut();
      expect(reloadCount, greaterThanOrEqualTo(1));
      expect(prefs.getString('skift_liked_tracks_v1'), isNull);
      expect(prefs.getStringList('skift_recent_searches_v1'), isNull);
      expect(prefs.getString('skift_last_played_track_v1'), isNull);
      expect(prefs.getBool('skift_minimal_color_scheme_v1'), isNull);
      expect(
        prefs.getKeys().where((k) => k.startsWith(PersonalLibraryController.prefix)),
        isEmpty,
      );
      expect(await cloudSync.readLocalDataOwnerUserId(), isNull);

      // Account B registers on the same device -> clean slate
      final okB = await ctrl.signUpWithEmail(
        fullName: 'Bob Two',
        firstName: 'Bob',
        lastName: 'Two',
        email: 'bob.two@gmail.com',
        password: 'SkiftPassword!2026',
      );
      expect(okB, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 25));

      expect(prefs.getString('skift_liked_tracks_v1'), isNull);
      expect(prefs.getStringList('skift_recent_searches_v1'), isNull);
      expect(await cloudSync.readLocalDataOwnerUserId(), ctrl.state.user?.id);
    },
  );

  test(
    'reconcileOnSessionStart wipes leftover foreign-owner local data before reconciling so Account A data is never uploaded to Account B',
    () async {
      final adapter = _EmptyCloudAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      const config = SkiftAppConfig(
        apiBaseUrl: 'https://api.example.com',
        supabaseUrl: 'https://demo.supabase.co',
        supabasePublishableKey: 'sb_publishable_test_key',
      );
      final cloudSync = SkiftCloudSyncService(config: config, dio: dio);

      // Seed local data owned by Account A (simulating a crash or forced switch)
      await cloudSync.prepareLocalStorageForUser('user_account_A');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'skift_liked_tracks_v1',
        jsonEncode([
          {'trackId': 'a1', 'title': 'Secret A Track', 'artist': 'Artist A'},
        ]),
      );
      await prefs.setStringList('skift_recent_searches_v1', ['secret A']);
      await cloudSync.markLocalDirty();

      // Same user resuming keeps local data intact
      expect(
        await cloudSync.prepareLocalStorageForUser('user_account_A'),
        isFalse,
      );
      expect(prefs.getString('skift_liked_tracks_v1'), isNotNull);

      // Brand-new Account B reconciles on the same device
      final now = DateTime.now().toUtc();
      final sessionB = AuthSession(
        user: SkiftUser(
          id: 'user_account_B',
          displayName: 'Account B',
          email: 'b@gmail.com',
          provider: AuthProviderType.email,
          createdAt: now,
          lastLoginAt: now,
          syncMode: AccountSyncMode.cloudSynced,
        ),
        accessToken: 'sb_jwt_token_b',
        signedInAt: now,
      );

      final result = await cloudSync.reconcileOnSessionStart(sessionB);
      expect(result.synced, isTrue);
      expect(result.direction, 'reset');
      expect(result.modifiedLocal, isTrue);
      expect(adapter.upsertCalls, 0);
      expect(prefs.getString('skift_liked_tracks_v1'), isNull);
      expect(prefs.getStringList('skift_recent_searches_v1'), isNull);
      expect(await cloudSync.readLocalDataOwnerUserId(), 'user_account_B');
    },
  );
}
