import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/auth/auth_models.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/local/local_profile_avatar_storage.dart';
import 'package:skift_app/core/models/profile_avatars.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_avatar_picker_sheet.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/tyfs_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'SkiftProfileAvatars exposes 10 unique illustrated characters, resolves URIs, and persists on local accounts',
    () async {
      expect(SkiftProfileAvatars.catalog.length, 10);
      final ids = SkiftProfileAvatars.catalog.map((a) => a.id).toSet();
      final paths =
          SkiftProfileAvatars.catalog.map((a) => a.assetPath).toSet();
      expect(ids.length, 10);
      expect(paths.length, 10);

      for (final avatar in SkiftProfileAvatars.catalog) {
        expect(SkiftProfileAvatars.isPresetUri(avatar.uri), isTrue);
        expect(SkiftProfileAvatars.fromUri(avatar.uri)?.id, avatar.id);
        expect(
          SkiftProfileAvatars.assetPathForUri(avatar.uri),
          avatar.assetPath,
        );
      }
      expect(
        SkiftProfileAvatars.isPresetUri('https://lh3.googleusercontent.com/a'),
        isFalse,
      );
      expect(SkiftProfileAvatars.fromUri('larrbi-avatar://unknown'), isNull);

      final storage = InMemoryAuthStorage();
      final service = SkiftAuthService(storage: storage);
      final session = await service.signUpWithEmail(
        fullName: 'Maya Cruz',
        firstName: 'Maya',
        lastName: 'Cruz',
        email: 'maya.cruz@gmail.com',
        password: 'SkiftPassword!2026',
      );
      expect(session.user.avatarUrl, isNull);

      final chosenUri = SkiftProfileAvatars.catalog[3].uri;
      final updated = await service.updateAvatarUrl(session, chosenUri);
      expect(updated.user.avatarUrl, chosenUri);

      final restored = await service.hydrateSession();
      expect(restored?.user.avatarUrl, chosenUri);

      // Re-signing in via email preserves the chosen character avatar
      await service.signOut();
      final reSigned = await service.signInWithEmail(
        email: 'maya.cruz@gmail.com',
        password: 'SkiftPassword!2026',
      );
      expect(reSigned.user.avatarUrl, chosenUri);
    },
  );

  testWidgets(
    'TyfsAvatarBadge renders bundled Image.asset for larrbi-avatar:// preset URIs',
    (tester) async {
      final preset = SkiftProfileAvatars.catalog.first;
      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: Center(
              child: TyfsAvatarBadge(
                size: 56,
                initials: 'MC',
                imageUrl: preset.uri,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ProfileAvatarPickerSheet supports Google photo retention and switching to any of the 10 Skift characters',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = InMemoryAuthStorage();
      final service = SkiftAuthService(storage: storage);
      final signedUp = await service.signUpWithEmail(
        fullName: 'Sam Lee',
        firstName: 'Sam',
        lastName: 'Lee',
        email: 'sam.lee@gmail.com',
        password: 'SkiftPassword!2026',
      );
      final googleSession = signedUp.copyWith(
        user: signedUp.user.copyWith(
          provider: AuthProviderType.google,
          avatarUrl: 'https://lh3.googleusercontent.com/sample-photo',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          authServiceProvider.overrideWithValue(service),
          authProvider.overrideWith(
            (ref) => AuthController(service, autoHydrate: false)
              ..state = AuthState(session: googleSession),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    key: const Key('open_picker_btn'),
                    onPressed: () => ProfileAvatarPickerSheet.show(
                      context,
                      initialAvatarUrl: googleSession.user.avatarUrl,
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_picker_btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('profile_avatar_picker_sheet')),
        findsOneWidget,
      );
      final backdropFinder = find.byKey(
        const Key('avatar_picker_liquid_backdrop'),
      );
      expect(backdropFinder, findsOneWidget);
      expect(tester.getTopLeft(backdropFinder), Offset.zero);
      final picker = find.byKey(const Key('profile_avatar_picker_sheet'));
      final decoration = tester.widget<Container>(picker).decoration! as BoxDecoration;
      expect(decoration.color, SkiftPalette.graphite);
      expect(tester.getTopLeft(picker).dy, greaterThan(0));
      expect(
        find.byKey(const Key('avatar_picker_photo_option')),
        findsOneWidget,
      );
      expect(find.text('Use Google Photo'), findsOneWidget);

      // Select character #10 (scroll down into view) and confirm
      final tenthOption = find.byKey(
        const Key('avatar_picker_option_10_rainbow_boop'),
      );
      await tester.dragUntilVisible(
        tenthOption,
        find.byKey(const Key('avatar_picker_scroll_view')),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(tenthOption);
      await tester.pumpAndSettle();

      expect(find.text('Use Rainbow Boop'), findsOneWidget);
      await tester.tap(find.byKey(const Key('avatar_picker_confirm_button')));
      await tester.pumpAndSettle();

      expect(
        container.read(authProvider).user?.avatarUrl,
        'larrbi-avatar://10_rainbow_boop',
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'ProfileAvatarPickerSheet first-login gate prompts once per email/Google user and skips subsequent logins',
    () async {
      final now = DateTime.now().toUtc();
      final freshEmailUser = SkiftUser(
        id: 'uid_email_01',
        displayName: 'New Listener',
        email: 'new.listener@gmail.com',
        provider: AuthProviderType.email,
        createdAt: now,
        lastLoginAt: now,
      );
      final freshGoogleUser = SkiftUser(
        id: 'uid_google_01',
        displayName: 'Google Listener',
        email: 'g.listener@gmail.com',
        avatarUrl: 'https://lh3.googleusercontent.com/photo',
        provider: AuthProviderType.google,
        createdAt: now,
        lastLoginAt: now,
      );
      final alreadyPresetUser = freshEmailUser.copyWith(
        id: 'uid_email_02',
        avatarUrl: 'larrbi-avatar://01_boogie_bot',
      );

      expect(
        await ProfileAvatarPickerSheet.shouldPromptForUser(freshEmailUser),
        isTrue,
      );
      expect(
        await ProfileAvatarPickerSheet.shouldPromptForUser(freshGoogleUser),
        isTrue,
      );
      expect(
        await ProfileAvatarPickerSheet.shouldPromptForUser(alreadyPresetUser),
        isFalse,
      );

      await ProfileAvatarPickerSheet.markPromptedForUser(freshEmailUser.id);
      await ProfileAvatarPickerSheet.markPromptedForUser(freshGoogleUser.id);

      expect(
        await ProfileAvatarPickerSheet.shouldPromptForUser(freshEmailUser),
        isFalse,
      );
      expect(
        await ProfileAvatarPickerSheet.shouldPromptForUser(freshGoogleUser),
        isFalse,
      );
    },
  );

  testWidgets(
    'Logged-out guest can customize profile icon from ProfileMenuSheet and reset back to default',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const ProfileMenuSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(authProvider).user, isNull);
      expect(container.read(appSettingsProvider).guestAvatarUri, isNull);

      final avatarBtn = find.byKey(const Key('profile_avatar_edit_button'));
      expect(avatarBtn, findsOneWidget);
      await tester.tap(avatarBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('profile_avatar_picker_sheet')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('avatar_picker_guest_default_option')),
        findsOneWidget,
      );

      final fuzzOption = find.byKey(
        const Key('avatar_picker_option_07_fuzz_dj'),
      );
      await tester.dragUntilVisible(
        fuzzOption,
        find.byKey(const Key('avatar_picker_scroll_view')),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(fuzzOption);
      await tester.pumpAndSettle();

      expect(find.text('Use Fuzz DJ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('avatar_picker_confirm_button')));
      await tester.pumpAndSettle();

      expect(
        container.read(appSettingsProvider).guestAvatarUri,
        'larrbi-avatar://07_fuzz_dj',
      );
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('skift_guest_avatar_uri_v1'),
        'larrbi-avatar://07_fuzz_dj',
      );

      // Re-open picker and reset to Default Guest Icon
      await tester.tap(avatarBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('avatar_picker_guest_default_option')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Use Default Icon'), findsOneWidget);
      await tester.tap(find.byKey(const Key('avatar_picker_confirm_button')));
      await tester.pumpAndSettle();

      expect(container.read(appSettingsProvider).guestAvatarUri, isNull);
      expect(prefs.getString('skift_guest_avatar_uri_v1'), isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Users can pick a device-local profile picture while guest or signed in without uploading',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Minimal valid 1x1 transparent PNG on disk for Image.file rendering.
      final tempDir = Directory.systemTemp.createTempSync('skift_avatar_test_');
      final sampleFile = File('${tempDir.path}${Platform.pathSeparator}me.png')
        ..writeAsBytesSync(const <int>[
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
          0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
          0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
          0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
          0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
          0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
          0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
          0x42, 0x60, 0x82,
        ]);
      addTearDown(() {
        LocalProfileAvatarStorage.testPickerOverride = null;
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      LocalProfileAvatarStorage.testPickerOverride = () async => sampleFile.path;

      final expectedUri =
          SkiftProfileAvatars.localFileUriForPath(sampleFile.path);
      expect(SkiftProfileAvatars.isLocalFileUri(expectedUri), isTrue);
      expect(
        SkiftProfileAvatars.localFilePathForUri(expectedUri),
        sampleFile.path,
      );

      // 1. Signed-in user picks local photo -> saved locally only, remote avatarUrl untouched
      final storage = InMemoryAuthStorage();
      final service = SkiftAuthService(storage: storage);
      final signedUp = await service.signUpWithEmail(
        fullName: 'Kai Reyes',
        firstName: 'Kai',
        lastName: 'Reyes',
        email: 'kai.reyes@gmail.com',
        password: 'SkiftPassword!2026',
      );
      const remotePhoto = 'https://lh3.googleusercontent.com/original-photo';
      final signedInSession = signedUp.copyWith(
        user: signedUp.user.copyWith(
          provider: AuthProviderType.google,
          avatarUrl: remotePhoto,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          authServiceProvider.overrideWithValue(service),
          authProvider.overrideWith(
            (ref) => AuthController(service, autoHydrate: false)
              ..state = AuthState(session: signedInSession),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: ProfileMenuSheet(onOpenLiked: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profile_avatar_edit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('avatar_picker_local_photo_option')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('avatar_picker_local_photo_option')));
      await tester.pumpAndSettle();
      expect(find.text('Use Device Photo'), findsOneWidget);

      await tester.tap(find.byKey(const Key('avatar_picker_confirm_button')));
      await tester.pumpAndSettle();

      final settings = container.read(appSettingsProvider);
      expect(settings.localAvatarPath, sampleFile.path);
      expect(
        settings.effectiveAvatarUrlFor(container.read(authProvider).user),
        expectedUri,
      );
      // Auth/account avatarUrl was NEVER overwritten or uploaded.
      expect(container.read(authProvider).user?.avatarUrl, remotePhoto);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('skift_local_profile_avatar_v1'),
        sampleFile.path,
      );

      // 2. Guest user resolves the same local avatar file and can switch back to a character
      container.read(authProvider.notifier).state = const AuthState();
      await tester.pumpAndSettle();
      expect(
        container.read(appSettingsProvider).effectiveAvatarUrlFor(null),
        expectedUri,
      );

      await tester.tap(find.byKey(const Key('profile_avatar_edit_button')));
      await tester.pumpAndSettle();
      final boogie = find.byKey(const Key('avatar_picker_option_01_boogie_bot'));
      await tester.dragUntilVisible(
        boogie,
        find.byKey(const Key('avatar_picker_scroll_view')),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(boogie);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('avatar_picker_confirm_button')));
      await tester.pumpAndSettle();

      expect(container.read(appSettingsProvider).localAvatarPath, isNull);
      expect(
        container.read(appSettingsProvider).guestAvatarUri,
        'larrbi-avatar://01_boogie_bot',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Avatar picker backdrop blur is never isolated by an ancestor FadeTransition or Opacity during open transition',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    key: const Key('open_picker_blur_test'),
                    onPressed: () => ProfileAvatarPickerSheet.show(context),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_picker_blur_test')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      final backdrop = find.byKey(const Key('avatar_picker_liquid_backdrop'));
      expect(backdrop, findsOneWidget);
      expect(tester.getTopLeft(backdrop), Offset.zero);
      expect(
        find.ancestor(of: backdrop, matching: find.byType(FadeTransition)),
        findsNothing,
      );
      expect(
        find.ancestor(of: backdrop, matching: find.byType(Opacity)),
        findsNothing,
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
