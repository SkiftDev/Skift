import '../../shared/widgets/classic_heading.dart';
import '../../shared/widgets/classic_backdrop.dart';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_crypto.dart';
import '../../core/auth/auth_models.dart';
import '../../core/cloud/skift_cloud_sync_service.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/aether_icons.dart';
import '../../shared/widgets/apple_x_settings.dart';
import '../../shared/widgets/inline_svg_icons.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/minx_m3e_kit.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../../shared/widgets/tyfs_widgets.dart';
import '../auth/widgets/auth_brand_artwork.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import 'profile_avatar_picker_sheet.dart';
import 'qr_device_login_sheet.dart';

/// Optional initial scroll focus when opening [AccountSettingsPage].
enum AccountSettingsSection {
  overview,
  security,
  cloud,
}

/// Full-screen Account Settings hub for signed-in Skift users:
/// - Profile & Identity (display name, change email, email verification, copy UID)
/// - Security & Sign-In (change password, password reset email, QR device login,
///   refresh session, revoke other devices)
/// - Cloud Storage & Sync (sync now, pull from cloud, named cloud snapshots/backups,
///   JSON data export)
/// - Connected Sign-In Method & Session Sign-Out controls
class AccountSettingsPage extends ConsumerStatefulWidget {
  const AccountSettingsPage({
    super.key,
    this.initialSection = AccountSettingsSection.overview,
  });

  final AccountSettingsSection initialSection;

  static Future<void> show(
    BuildContext context, {
    AccountSettingsSection initialSection = AccountSettingsSection.overview,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => AccountSettingsPage(
          initialSection: initialSection,
        ),
        transitionsBuilder: (_, anim, __, child) {
          final curved = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  ConsumerState<AccountSettingsPage> createState() =>
      _AccountSettingsPageState();
}

class _AccountSettingsPageState extends ConsumerState<AccountSettingsPage> {
  final GlobalKey _securitySectionKey = GlobalKey();
  final GlobalKey _cloudSectionKey = GlobalKey();

  SkiftCloudSyncSnapshot? _localSnapshot;
  bool _syncingCloud = false;
  bool _pullingCloud = false;
  bool _copiedId = false;
  String? _bannerMessage;
  bool _bannerIsError = false;

  @override
  void initState() {
    super.initState();
    _loadLocalSnapshot();
    if (widget.initialSection != AccountSettingsSection.overview) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToInitialSection();
      });
    }
  }

  void _scrollToInitialSection() {
    if (!mounted) return;
    final targetKey = switch (widget.initialSection) {
      AccountSettingsSection.security => _securitySectionKey,
      AccountSettingsSection.cloud => _cloudSectionKey,
      AccountSettingsSection.overview => null,
    };
    final targetContext = targetKey?.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: 0.06,
      );
    }
  }

  Future<void> _loadLocalSnapshot() async {
    try {
      final snap = await ref.read(cloudSyncServiceProvider).readLocalSnapshot();
      if (mounted) {
        setState(() => _localSnapshot = snap);
      }
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  void _showBanner(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _bannerMessage = message;
      _bannerIsError = isError;
    });
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final m = months[(local.month - 1).clamp(0, 11)];
    return '$m ${local.day}, ${local.year}';
  }

  String _formatTimestamp(DateTime? dt) {
    if (dt == null) return 'Not synced yet';
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${_formatDate(local)} · $hh:$mm';
  }

  Future<void> _handleSyncNow() async {
    if (_syncingCloud) return;
    JiggFeedback.playTap(ref);
    setState(() => _syncingCloud = true);
    final res = await ref.read(authProvider.notifier).syncCloudNow();
    await _loadLocalSnapshot();
    if (!mounted) return;
    setState(() => _syncingCloud = false);
    if (res.synced) {
      _showBanner('Cloud library & presets synced.');
    } else if (res.direction == 'skipped') {
      _showBanner(
        'Cloud sync is available for signed-in Skift Cloud accounts.',
        isError: false,
      );
    } else {
      _showBanner(
        res.errorMessage ?? 'Could not reach Skift Cloud right now.',
        isError: true,
      );
    }
  }

  Future<void> _handlePullFromCloud() async {
    if (_pullingCloud) return;
    JiggFeedback.playTap(ref);
    setState(() => _pullingCloud = true);
    final res = await ref.read(authProvider.notifier).pullCloudNow();
    await _loadLocalSnapshot();
    if (!mounted) return;
    setState(() => _pullingCloud = false);
    if (res.synced && res.direction == 'pulled') {
      _showBanner('Latest library & FX presets pulled from Skift Cloud.');
    } else if (res.direction == 'skipped') {
      _showBanner('No newer cloud snapshot found to pull.');
    } else {
      _showBanner(
        res.errorMessage ?? 'Could not pull data from Skift Cloud.',
        isError: true,
      );
    }
  }

  Future<void> _handleExportAccountJson(SkiftUser user) async {
    JiggFeedback.playTap(ref);
    final snap = _localSnapshot ??
        await ref.read(cloudSyncServiceProvider).readLocalSnapshot();
    final exportPayload = <String, dynamic>{
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'account': <String, dynamic>{
        'id': user.id,
        'displayName': user.displayName,
        'email': user.email,
        'provider': user.provider.id,
        'syncMode': user.syncMode.name,
        'isVerified': user.isVerified,
        'createdAt': user.createdAt.toUtc().toIso8601String(),
      },
      'librarySummary': <String, dynamic>{
        'likedTracksCount': snap.likedTracks.length,
        'listeningHistoryCount': snap.listeningHistory.length,
        'fxPresetsCount': snap.fxPresets.length,
        'radioSavedStationsCount': snap.radioSavedStations.length,
        'radioCustomStreamsCount': snap.radioCustomStreams.length,
        'hasActiveAutoEq': snap.activeAutoEq != null,
      },
      'snapshot': snap.toRow(user.id),
    };
    final pretty = const JsonEncoder.withIndent('  ').convert(exportPayload);
    await Clipboard.setData(ClipboardData(text: pretty));
    if (!mounted) return;
    _showBanner('Account & library JSON export copied to clipboard.');
  }

  Future<void> _handleSignOut({bool allDevices = false}) async {
    JiggFeedback.playTap(ref);
    if (allDevices) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final t = ctx.tokens;
          return AlertDialog(
            backgroundColor: t.sheet,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: t.border),
            ),
            title: Text(
              'Sign out all devices?',
              style: ctx.text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            content: Text(
              'This will revoke every active Skift Cloud session on phones, desktops, and browsers including this device.',
              style: ctx.text.bodySmall?.copyWith(color: t.inkMuted),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: t.danger,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Sign out all'),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !mounted) return;
    }

    await ref.read(authProvider.notifier).signOut(allDevices: allDevices);
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  Future<void> _openEditDisplayNameModal(SkiftUser user) async {
    JiggFeedback.playTap(ref);
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditDisplayNameModal(initialName: user.displayName),
    );
    if (updated == true && mounted) {
      _showBanner('Display name updated.');
    }
  }

  Future<void> _openChangeEmailModal(SkiftUser user) async {
    JiggFeedback.playTap(ref);
    if (user.provider != AuthProviderType.email) {
      _showBanner(
        'Email is managed by ${user.provider.displayName} for this account.',
      );
      return;
    }
    final resultMsg = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChangeEmailModal(currentEmail: user.email),
    );
    if (resultMsg != null && resultMsg.isNotEmpty && mounted) {
      _showBanner(resultMsg);
    }
  }

  Future<void> _openChangePasswordModal(SkiftUser user) async {
    JiggFeedback.playTap(ref);
    if (user.provider != AuthProviderType.email) {
      _showBanner(
        'Password is managed by ${user.provider.displayName} for this account.',
      );
      return;
    }
    final resultMsg = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ChangePasswordModal(),
    );
    if (resultMsg != null && resultMsg.isNotEmpty && mounted) {
      _showBanner(resultMsg);
    }
  }

  Future<void> _openCloudBackupsModal(AuthSession session) async {
    JiggFeedback.playTap(ref);
    final msg = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CloudBackupsModal(session: session),
    );
    await _loadLocalSnapshot();
    if (msg != null && msg.isNotEmpty && mounted) {
      _showBanner(msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authState = ref.watch(authProvider);
    final spotifySync = ref.watch(spotifySyncProvider);
    final session = authState.session;
    final user = authState.user;

    if (user == null || session == null) {
      return Scaffold(
        key: const Key('account_settings_page'),
        backgroundColor: tokens.canvas,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Signed out',
                  style: context.text.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Back'),
                ),
              ],
            ),
          ),
        ).withClassicArt(context),
      );
    }

    final isCloudAccount = user.syncMode == AccountSyncMode.cloudSynced;
    final isEmailAccount = user.provider == AuthProviderType.email;

    return Scaffold(
      key: const Key('account_settings_page'),
      backgroundColor: tokens.isAppleX
          ? AppleXSettings.canvas(context)
          : SoundLabMinimalPalette.canvas(context),
      body: SafeArea(
        child: Column(
          children: [
            if (tokens.isAppleX)
              AppleXSettingsHeader(
                title: 'Account Settings',
                closeLabel: 'Close account settings',
                buttonKey: const Key('account_settings_close_button'),
                onClose: () {
                  JiggFeedback.playTap(ref);
                  Navigator.of(context).maybePop();
                },
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                child: Row(
                  children: [
                    SizedBox(
                      key: const Key('account_settings_header_icon'),
                      width: 24,
                      height: 24,
                      child: Center(
                        child: buildInlineOrAssetSvg(
                          kAccountSettingsIconAsset,
                          size: 22,
                          colorFilter: ColorFilter.mode(
                            SoundLabMinimalPalette.primaryText(context),
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: context.tokens.isClassic ? const ClassicHeading('Account Settings', size: 24)
                          : Text(
                        'Account Settings',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleLarge?.copyWith(
                          color: SoundLabMinimalPalette.primaryText(context),
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Close account settings',
                      child: GestureDetector(
                        key: const Key('account_settings_close_button'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          JiggFeedback.playTap(ref);
                          Navigator.of(context).maybePop();
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? Colors.white.withAlpha(12)
                                : SoundLabMinimalPalette.lightCard,
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withAlpha(28)
                                  : SoundLabMinimalPalette.hairline(context),
                              width: 0.8,
                            ),
                          ),
                          child: Center(
                            child: TyfsIcon(
                              TyfsIconGlyph.close,
                              size: 16,
                              color: SoundLabMinimalPalette.primaryText(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            Expanded(
              child: ListView(
                key: const Key('account_settings_scroll_view'),
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 42),
                physics: SkiftScrollPhysics.sheet,
                children: [
                  if (_bannerMessage != null) ...[
                    Container(
                      key: const Key('account_settings_status_banner'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: !_bannerIsError && tokens.isMinimal
                            ? tokens.surfaceHigh
                            : (_bannerIsError ? tokens.danger : tokens.accent)
                                .withAlpha(24),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: !_bannerIsError && tokens.isMinimal
                              ? tokens.border
                              : (_bannerIsError ? tokens.danger : tokens.accent)
                                  .withAlpha(110),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _bannerIsError
                                ? Icons.error_outline_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 18,
                            color: _bannerIsError
                                ? tokens.danger
                                : (tokens.isMinimal
                                    ? tokens.ink
                                    : tokens.accent),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _bannerMessage!,
                              style: context.text.bodySmall?.copyWith(
                                color: _bannerIsError
                                    ? tokens.danger
                                    : tokens.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _bannerMessage = null),
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: tokens.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 1. Account Identity Hero Card (iOS 26 obsidian glass)
                  Container(
                    key: const Key('account_identity_hero_card'),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isDark
                            ? const [Color(0xFF13151A), Color(0xFF0A0B0E)]
                            : const [
                                SoundLabMinimalPalette.lightCard,
                                SoundLabMinimalPalette.lightWell,
                              ],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withAlpha(26)
                            : SoundLabMinimalPalette.hairline(context),
                        width: 0.8,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                TyfsAvatarBadge(
                                  key: const Key('account_avatar_edit_button'),
                                  size: 54,
                                  initials: user.initials,
                                  imageUrl: ref.watch(
                                    appSettingsProvider.select(
                                      (s) => s.effectiveAvatarUrlFor(user),
                                    ),
                                  ),
                                  onTap: () {
                                    JiggFeedback.playTap(ref);
                                    ProfileAvatarPickerSheet.show(
                                      context,
                                      initialAvatarUrl: ref
                                          .read(appSettingsProvider)
                                          .effectiveAvatarUrlFor(user),
                                    );
                                  },
                                ),
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: IgnorePointer(
                                    child: Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color: tokens.accent,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: tokens.surface,
                                          width: 1.8,
                                        ),
                                      ),
                                      child: Center(
                                        child: AetherIcons.buildAccountGlyph(
                                          AetherAccountGlyph.editPencil,
                                          size: 11,
                                          color: tokens.onAccent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          user.displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.text.titleLarge
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _AccountBadgePill(user: user),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    user.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall,
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      _TinyStatusChip(
                                        key: const Key(
                                          'account_email_status_chip',
                                        ),
                                        label: user.isVerified
                                            ? 'EMAIL VERIFIED'
                                            : 'UNVERIFIED',
                                        color: user.isVerified
                                            ? const Color(0xFF4ADE80)
                                            : tokens.sunnyYellow,
                                      ),
                                      _TinyStatusChip(
                                        key: const Key('account_joined_chip'),
                                        label:
                                            'JOINED ${_formatDate(user.createdAt).toUpperCase()}',
                                        color: tokens.inkMuted,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.surfaceHigh.withAlpha(180),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Row(
                            children: [
                              Text(
                                'ACCOUNT ID',
                                style: SkiftTheme.mono(
                                  color: tokens.inkMuted,
                                  size: 9,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  user.id,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SkiftTheme.mono(
                                    color: tokens.ink,
                                    size: 11,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                key: const Key('account_copy_uid_button'),
                                onTap: () async {
                                  JiggFeedback.playTap(ref);
                                  await Clipboard.setData(
                                    ClipboardData(text: user.id),
                                  );
                                  if (!mounted) return;
                                  setState(() => _copiedId = true);
                                  Future<void>.delayed(
                                    const Duration(milliseconds: 1400),
                                    () {
                                      if (mounted) {
                                        setState(() => _copiedId = false);
                                      }
                                    },
                                  );
                                },
                                child: Text(
                                  _copiedId ? 'COPIED' : 'COPY',
                                  style: SkiftTheme.mono(
                                    color: tokens.isMinimal
                                        ? tokens.ink
                                        : tokens.accent,
                                    size: 9.5,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. PROFILE & IDENTITY
                  const _AccountSectionLabel('PROFILE & IDENTITY'),
                  _AccountGroupCard(
                    children: [
                      _AccountActionRow(
                        key: const Key('account_edit_name_row'),
                        aetherGlyph: AetherAccountGlyph.displayName,
                        accent: tokens.accent,
                        title: 'Display name',
                        subtitle: user.displayName,
                        onTap: () => _openEditDisplayNameModal(user),
                      ),
                      _AccountActionRow(
                        key: const Key('account_change_email_row'),
                        aetherGlyph: AetherAccountGlyph.email,
                        accent: SkiftPalette.iceCyan,
                        title: 'Change email address',
                        subtitle: isEmailAccount
                            ? user.email
                            : 'Managed by ${user.provider.displayName}',
                        onTap: () => _openChangeEmailModal(user),
                      ),
                      _AccountActionRow(
                        key: const Key('account_verify_email_row'),
                        aetherGlyph: user.isVerified
                            ? AetherAccountGlyph.verified
                            : AetherAccountGlyph.unverified,
                        accent: user.isVerified
                            ? const Color(0xFF4ADE80)
                            : tokens.sunnyYellow,
                        title: 'Email verification',
                        subtitle: user.isVerified
                            ? 'Verified · ${user.email}'
                            : (isCloudAccount
                                ? 'Tap to resend verification link'
                                : 'Available on Skift Cloud accounts'),
                        trailingText: user.isVerified ? 'VERIFIED' : 'RESEND',
                        onTap: user.isVerified
                            ? null
                            : () async {
                                JiggFeedback.playTap(ref);
                                final ok = await ref
                                    .read(authProvider.notifier)
                                    .resendVerificationEmail();
                                if (!mounted) return;
                                final st = ref.read(authProvider);
                                _showBanner(
                                  ok
                                      ? (st.infoMessage ??
                                          'Verification email sent.')
                                      : (st.errorMessage ??
                                          'Could not resend verification email.'),
                                  isError: !ok,
                                );
                                ref.read(authProvider.notifier).clearMessages();
                              },
                      ),
                    ],
                  ),

                  // 3. SECURITY & SIGN-IN
                  KeyedSubtree(
                    key: _securitySectionKey,
                    child: const _AccountSectionLabel('SECURITY & SIGN-IN'),
                  ),
                  _AccountGroupCard(
                    children: [
                      _AccountActionRow(
                        key: const Key('account_change_password_row'),
                        aetherGlyph: AetherAccountGlyph.password,
                        accent: tokens.sunnyYellow,
                        title: 'Change password',
                        subtitle: isEmailAccount
                            ? 'Update your account password'
                            : 'Managed by ${user.provider.displayName}',
                        onTap: () => _openChangePasswordModal(user),
                      ),
                      if (isEmailAccount)
                        _AccountActionRow(
                          key: const Key('account_password_reset_row'),
                          aetherGlyph: AetherAccountGlyph.resendMail,
                          accent: SkiftPalette.tangerine,
                          title: 'Send password reset email',
                          subtitle: 'Email a recovery link to ${user.email}',
                          onTap: () async {
                            JiggFeedback.playTap(ref);
                            final ok = await ref
                                .read(authProvider.notifier)
                                .sendPasswordResetEmail(email: user.email);
                            if (!mounted) return;
                            final st = ref.read(authProvider);
                            _showBanner(
                              ok
                                  ? (st.infoMessage ??
                                      'Password reset link sent.')
                                  : (st.errorMessage ??
                                      'Could not send password reset email.'),
                              isError: !ok,
                            );
                            ref.read(authProvider.notifier).clearMessages();
                          },
                        ),
                      _AccountActionRow(
                        key: const Key('account_qr_login_row'),
                        svgAsset: kQrCodeIconAsset,
                        accent: SkiftPalette.iceCyan,
                        title: 'QR login · Link another device',
                        subtitle:
                            'Approve desktop or web sign-in via QR or 6-char code',
                        trailingText: 'QR',
                        onTap: () {
                          JiggFeedback.playTap(ref);
                          QrDeviceLoginSheet.show(context);
                        },
                      ),
                      _AccountActionRow(
                        key: const Key('account_refresh_session_row'),
                        aetherGlyph: AetherAccountGlyph.reauth,
                        accent: SkiftPalette.electricViolet,
                        title: 'Refresh account session',
                        subtitle:
                            'Last sign-in ${_formatTimestamp(user.lastLoginAt)}',
                        onTap: authState.isLoading
                            ? null
                            : () async {
                                JiggFeedback.playTap(ref);
                                final ok = await ref
                                    .read(authProvider.notifier)
                                    .refreshAccountSession();
                                if (!mounted) return;
                                final st = ref.read(authProvider);
                                _showBanner(
                                  ok
                                      ? (st.infoMessage ??
                                          'Account session refreshed.')
                                      : (st.errorMessage ??
                                          'Could not refresh session.'),
                                  isError: !ok,
                                );
                                ref.read(authProvider.notifier).clearMessages();
                              },
                      ),
                      _AccountActionRow(
                        key: const Key('account_sign_out_others_row'),
                        aetherGlyph: AetherAccountGlyph.devices,
                        accent: SkiftPalette.coralRed,
                        title: 'Sign out other devices',
                        subtitle:
                            'Revoke sessions on other phones & browsers, stay signed in here',
                        onTap: authState.isLoading
                            ? null
                            : () async {
                                JiggFeedback.playTap(ref);
                                final ok = await ref
                                    .read(authProvider.notifier)
                                    .signOutOtherDevices();
                                if (!mounted) return;
                                final st = ref.read(authProvider);
                                _showBanner(
                                  ok
                                      ? (st.infoMessage ??
                                          'Other devices signed out.')
                                      : (st.errorMessage ??
                                          'Could not sign out other devices.'),
                                  isError: !ok,
                                );
                                ref.read(authProvider.notifier).clearMessages();
                              },
                      ),
                    ],
                  ),

                  // 4. CLOUD STORAGE & BACKUPS
                  KeyedSubtree(
                    key: _cloudSectionKey,
                    child: const _AccountSectionLabel('CLOUD STORAGE & SYNC'),
                  ),
                  _AccountGroupCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                buildInlineOrAssetSvg(
                                  kCloudStorageIconAsset,
                                  size: 18,
                                  colorFilter: ColorFilter.mode(
                                    SoundLabMinimalPalette.primaryText(context),
                                    BlendMode.srcIn,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Skift Cloud Snapshot',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            context.text.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        _formatTimestamp(
                                          _localSnapshot?.updatedAt,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: SkiftTheme.mono(
                                          color: tokens.inkMuted,
                                          size: 9,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _MiniCloudStat(
                                    label: 'LIKED',
                                    value:
                                        '${_localSnapshot?.likedTracks.length ?? 0}',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _MiniCloudStat(
                                    label: 'PRESETS',
                                    value:
                                        '${_localSnapshot?.fxPresets.length ?? 0}',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _MiniCloudStat(
                                    label: 'RADIO',
                                    value:
                                        '${_localSnapshot?.radioSavedStations.length ?? 0}',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _MiniCloudStat(
                                    label: 'HISTORY',
                                    value:
                                        '${_localSnapshot?.listeningHistory.length ?? 0}',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      _AccountActionRow(
                        key: const Key('account_cloud_sync_now_row'),
                        svgAsset: kCloudSyncIconAsset,
                        accent: tokens.accent,
                        title: _syncingCloud
                            ? 'Syncing to Skift Cloud...'
                            : 'Sync library & presets now',
                        subtitle:
                            'Push likes, history, FX presets, AutoEQ & radio to Cloud',
                        isLoading: _syncingCloud,
                        onTap: _syncingCloud ? null : _handleSyncNow,
                      ),
                      _AccountActionRow(
                        key: const Key('account_cloud_pull_row'),
                        aetherGlyph: AetherAccountGlyph.cloudPull,
                        accent: SkiftPalette.iceCyan,
                        title: _pullingCloud
                            ? 'Pulling from Cloud...'
                            : 'Pull latest from Skift Cloud',
                        subtitle:
                            'Restore your latest synced state from another device',
                        isLoading: _pullingCloud,
                        onTap: _pullingCloud ? null : _handlePullFromCloud,
                      ),
                      _AccountActionRow(
                        key: const Key('account_cloud_backups_row'),
                        svgAsset: kCloudStorageIconAsset,
                        accent: SkiftPalette.electricViolet,
                        title: 'Cloud snapshots & backups',
                        subtitle:
                            'Create, restore, or manage named cloud recovery points',
                        onTap: () => _openCloudBackupsModal(session),
                      ),
                      _AccountActionRow(
                        key: const Key('account_export_data_row'),
                        aetherGlyph: AetherAccountGlyph.exportJson,
                        accent: tokens.sunnyYellow,
                        title: 'Export account & library data',
                        subtitle:
                            'Copy a portable JSON backup of your profile & library',
                        onTap: () => _handleExportAccountJson(user),
                      ),
                    ],
                  ),

                  // 5. CONNECTED SIGN-IN METHOD
                  const _AccountSectionLabel('CONNECTED SIGN-IN'),
                  _AccountGroupCard(
                    children: [
                      _AccountActionRow(
                        svgAsset: user.provider == AuthProviderType.email
                            ? kCloudStorageIconAsset
                            : null,
                        leadingWidget: user.provider == AuthProviderType.email
                            ? null
                            : SocialProviderGlyph(
                                provider: user.provider,
                                size: 18,
                              ),
                        accent: switch (user.provider) {
                          AuthProviderType.facebook => const Color(0xFF1877F2),
                          AuthProviderType.google => const Color(0xFF4285F4),
                          AuthProviderType.spotify => const Color(0xFF1DB954),
                          AuthProviderType.email => tokens.accent,
                        },
                        title: user.provider == AuthProviderType.email
                            ? 'Skift Cloud Account'
                            : '${user.provider.displayName} OAuth',
                        subtitle: user.email,
                        trailingText: user.provider == AuthProviderType.email
                            ? user.provider.badgeLabel
                            : null,
                        onTap: null,
                      ),
                      if (user.provider == AuthProviderType.spotify)
                        _AccountActionRow(
                          svgAsset: kCloudSyncIconAsset,
                          accent: const Color(0xFF1DB954),
                          title: spotifySync.isSyncing
                              ? 'Syncing Spotify playlists...'
                              : 'Sync Spotify playlists',
                          subtitle:
                              '${spotifySync.playlists.length} playlists synced',
                          isLoading: spotifySync.isSyncing,
                          onTap: spotifySync.isSyncing
                              ? null
                              : () {
                                  JiggFeedback.playTap(ref);
                                  ref
                                      .read(spotifySyncProvider.notifier)
                                      .syncAllPlaylists();
                                },
                        ),
                    ],
                  ),

                  // 6. SESSION & DANGER ZONE
                  const _AccountSectionLabel('SESSION & ACCOUNT ACTIONS'),
                  _AccountGroupCard(
                    children: [
                      _AccountActionRow(
                        key: const Key('account_clear_sync_cache_row'),
                        aetherGlyph: AetherAccountGlyph.clearLocal,
                        accent: tokens.inkMuted,
                        title: 'Reset local sync timestamp',
                        subtitle:
                            'Forces a fresh cloud reconciliation on next sync',
                        onTap: () async {
                          JiggFeedback.playTap(ref);
                          await ref
                              .read(cloudSyncServiceProvider)
                              .clearLocalSyncMetadata();
                          await _loadLocalSnapshot();
                          _showBanner(
                            'Local sync timestamp reset. Tap Sync Now to reconcile.',
                          );
                        },
                      ),
                      _AccountActionRow(
                        key: const Key('account_sign_out_button'),
                        aetherGlyph: AetherAccountGlyph.signOut,
                        accent: SkiftPalette.coralRed,
                        title: 'Sign out of this device',
                        subtitle: 'Switch back to Guest Listener mode locally',
                        isDestructive: true,
                        onTap: () => _handleSignOut(allDevices: false),
                      ),
                      if (isCloudAccount)
                        _AccountActionRow(
                          key: const Key('account_sign_out_all_button'),
                          aetherGlyph: AetherAccountGlyph.signOutAll,
                          accent: SkiftPalette.coralRed,
                          title: 'Sign out of all devices',
                          subtitle:
                              'Revoke tokens everywhere and sign out here',
                          isDestructive: true,
                          onTap: () => _handleSignOut(allDevices: true),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ).withClassicArt(context),
    );
  }
}

class _AccountBadgePill extends StatelessWidget {
  const _AccountBadgePill({required this.user});

  final SkiftUser user;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (user.provider != AuthProviderType.email) {
      return SocialProfileIcon(provider: user.provider);
    }
    final pillFg = tokens.isMinimal ? tokens.ink : tokens.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: tokens.isMinimal
            ? tokens.surfaceHigh
            : tokens.accent.withAlpha(32),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: tokens.isMinimal
              ? tokens.border
              : tokens.accent.withAlpha(110),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          buildInlineOrAssetSvg(
            kCloudStorageIconAsset,
            size: 12,
            colorFilter: ColorFilter.mode(pillFg, BlendMode.srcIn),
          ),
          const SizedBox(width: 4),
          Text(
            user.provider.badgeLabel,
            style: SkiftTheme.mono(
              color: pillFg,
              size: 8.5,
              weight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _TinyStatusChip extends StatelessWidget {
  const _TinyStatusChip({
    super.key,
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Text(
        label,
        style: SkiftTheme.mono(
          color: color,
          size: 8,
          weight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MiniCloudStat extends StatelessWidget {
  const _MiniCloudStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: tokens.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: context.text.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: SkiftTheme.mono(
              color: tokens.inkMuted,
              size: 7.5,
              weight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountSectionLabel extends StatelessWidget {
  const _AccountSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      return Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: AppleXSettingsLabel(text),
      );
    }
    final isMR = context.tokens.isMinxM3e;
    return Padding(
      padding: EdgeInsets.fromLTRB(isMR ? 14 : 4, 20, 4, 8),
      child: Text(
        text,
        style: isMR
            ? TextStyle(
                color: MinxPalette.secondaryLabel(context),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.65,
              )
            : SkiftTheme.mono(
                color: context.tokens.inkMuted,
                size: 9.5,
                weight: FontWeight.w700,
              ),
      ),
    );
  }
}

class _AccountGroupCard extends StatelessWidget {
  const _AccountGroupCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) return AppleXSettingsGroup(children: children);
    final tokens = context.tokens;
    final isMR = tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hairline = SoundLabMinimalPalette.hairline(context);
    final dividerColor = isMR ? MinxPalette.separator(context) : hairline;
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1 &&
          children[i] is! Divider &&
          children[i + 1] is! Divider) {
        items.add(
          Divider(
            height: isMR ? 0.55 : 1,
            thickness: isMR ? 0.55 : 1,
            indent: isMR ? 56 : 50,
            endIndent: isMR ? 0 : 16,
            color: dividerColor,
          ),
        );
      }
    }
    return Container(
      decoration: BoxDecoration(
        color: isMR
            ? MinxPalette.groupedSurface(context)
            : (isDark
                ? const Color(0xFF0E1014)
                : SoundLabMinimalPalette.lightCard),
        borderRadius: BorderRadius.circular(isMR ? 18 : 22),
        border: Border.all(
          color: isMR ? MinxPalette.glassBorder(context) : hairline,
          width: isMR ? 0.65 : 0.75,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: items),
    );
  }
}

class _AccountActionRow extends StatelessWidget {
  const _AccountActionRow({
    super.key,
    this.svgAsset,
    this.aetherGlyph,
    this.leadingWidget,
    required this.accent,
    required this.title,
    required this.subtitle,
    this.trailingText,
    this.isLoading = false,
    this.isDestructive = false,
    this.onTap,
  });

  final String? svgAsset;
  final AetherAccountGlyph? aetherGlyph;
  final Widget? leadingWidget;
  final Color accent;
  final String title;
  final String subtitle;
  final String? trailingText;
  final bool isLoading;
  final bool isDestructive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      return AppleXSettingsRow(
        title: title,
        subtitle: subtitle,
        value: trailingText,
        destructive: isDestructive,
        onTap: isLoading ? null : onTap,
        trailing: isLoading
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : null,
      );
    }
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMutedAccent = accent == tokens.inkMuted;
    final Color effectiveAccent;
    if (isDestructive) {
      effectiveAccent = tokens.danger;
    } else if (tokens.isMinimal) {
      effectiveAccent = isMutedAccent ? tokens.inkMuted : tokens.ink;
    } else if (isDark || isMutedAccent) {
      effectiveAccent = accent;
    } else {
      final hsl = HSLColor.fromColor(accent);
      effectiveAccent = hsl
          .withLightness((hsl.lightness * 0.65).clamp(0.22, 0.44))
          .toColor();
    }
    final useMinimalChrome = tokens.isMinimal && !isDestructive;
    final isMR = tokens.isMinxM3e;
    final iconContent = Center(
      child: leadingWidget != null
          ? leadingWidget!
          : aetherGlyph != null
              ? AetherIcons.buildAccountGlyph(
                  aetherGlyph!,
                  size: isMR ? 18 : 20,
                  color: isDestructive
                      ? tokens.danger
                      : SoundLabMinimalPalette.primaryText(context),
                )
              : svgAsset != null
                  ? buildInlineOrAssetSvg(
                      svgAsset!,
                      size: isMR ? 18 : 20,
                      colorFilter: ColorFilter.mode(
                        isDestructive
                            ? tokens.danger
                            : SoundLabMinimalPalette.primaryText(context),
                        BlendMode.srcIn,
                      ),
                    )
                  : AetherIcons.buildAccountGlyph(
                      AetherAccountGlyph.displayName,
                      size: isMR ? 18 : 20,
                      color: isDestructive
                          ? tokens.danger
                          : SoundLabMinimalPalette.primaryText(context),
                    ),
    );

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(isMR ? 16 : 0),
        splashColor: isMR ? MinxPalette.label(context).withAlpha(18) : null,
        highlightColor: isMR ? MinxPalette.label(context).withAlpha(10) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              isMR
                  ? Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: isDestructive
                            ? tokens.danger.withAlpha(28)
                            : MinxPalette.elevatedFill(context),
                        borderRadius: BorderRadius.circular(8.5),
                      ),
                      child: iconContent,
                    )
                  : SizedBox(
                      width: 24,
                      height: 24,
                      child: iconContent,
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: isDestructive
                            ? tokens.danger
                            : (isMR ? MinxPalette.label(context) : tokens.ink),
                        fontSize: isMR ? 15 : null,
                        fontWeight: isMR ? FontWeight.w500 : FontWeight.w700,
                        letterSpacing: isMR ? -0.2 : null,
                      ),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isLoading)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: effectiveAccent,
                ),
              )
            else if (trailingText != null)
              isMR
                  ? MinxFidelityBadge(label: trailingText!)
                  : Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3.5,),
                      decoration: BoxDecoration(
                        color: useMinimalChrome
                            ? tokens.surfaceHigh
                            : effectiveAccent.withAlpha(24),
                        borderRadius: BorderRadius.circular(8),
                        border: useMinimalChrome
                            ? Border.all(color: tokens.border)
                            : null,
                      ),
                      child: Text(
                        trailingText!,
                        style: SkiftTheme.mono(
                          color: effectiveAccent,
                          size: 8.5,
                          weight: FontWeight.w800,
                        ),
                      ),
                    )
            else if (onTap != null)
              TyfsIcon(
                TyfsIconGlyph.chevronRight,
                size: 15,
                color: isMR ? MinxPalette.tertiaryLabel(context) : tokens.inkMuted,
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _EditDisplayNameModal extends ConsumerStatefulWidget {
  const _EditDisplayNameModal({required this.initialName});

  final String initialName;

  @override
  ConsumerState<_EditDisplayNameModal> createState() =>
      _EditDisplayNameModalState();
}

class _EditDisplayNameModalState extends ConsumerState<_EditDisplayNameModal> {
  late final TextEditingController _ctrl;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final validationErr = AuthCrypto.validateFullName(_ctrl.text);
    if (validationErr != null) {
      setState(() => _error = validationErr);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final ok =
        await ref.read(authProvider.notifier).updateDisplayName(_ctrl.text);
    if (!mounted) return;
    if (ok) {
      ref.read(authProvider.notifier).clearMessages();
      Navigator.of(context).pop(true);
    } else {
      final err = ref.read(authProvider).errorMessage;
      ref.read(authProvider.notifier).clearMessages();
      setState(() {
        _saving = false;
        _error = err ?? 'Could not update display name.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        key: const Key('profile_edit_name_sheet'),
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
        decoration: BoxDecoration(
          color: context.modalSheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Edit display name',
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('profile_edit_name_close'),
                    tooltip: 'Close',
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    icon: TyfsIcon(
                      TyfsIconGlyph.close,
                      size: 18,
                      color: tokens.inkMuted,
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                _ModalErrorBanner(
                  key: const Key('profile_edit_name_error'),
                  message: _error!,
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('profile_edit_name_field'),
                controller: _ctrl,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  hintText: 'Your display name',
                  filled: true,
                  fillColor: tokens.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: tokens.border),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('profile_edit_name_save'),
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.accent,
                    foregroundColor: tokens.onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _saving ? 'Saving...' : 'Save name',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChangeEmailModal extends ConsumerStatefulWidget {
  const _ChangeEmailModal({required this.currentEmail});

  final String currentEmail;

  @override
  ConsumerState<_ChangeEmailModal> createState() => _ChangeEmailModalState();
}

class _ChangeEmailModalState extends ConsumerState<_ChangeEmailModal> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final emailErr = AuthCrypto.validateSignUpEmail(_emailCtrl.text);
    if (emailErr != null) {
      setState(() => _error = emailErr);
      return;
    }
    if (_emailCtrl.text.trim().toLowerCase() ==
        widget.currentEmail.trim().toLowerCase()) {
      setState(() => _error = 'Enter a different email address.');
      return;
    }
    if (_passwordCtrl.text.isEmpty) {
      setState(() => _error = 'Enter your current password to confirm.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await ref.read(authProvider.notifier).changeEmail(
          newEmail: _emailCtrl.text,
          currentPassword: _passwordCtrl.text,
        );
    if (!mounted) return;
    final st = ref.read(authProvider);
    ref.read(authProvider.notifier).clearMessages();
    if (ok) {
      Navigator.of(context).pop(st.infoMessage ?? 'Email updated.');
    } else {
      setState(() {
        _saving = false;
        _error = st.errorMessage ?? 'Could not update email address.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        key: const Key('account_change_email_sheet'),
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
        decoration: BoxDecoration(
          color: context.modalSheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Change email address',
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    icon: TyfsIcon(
                      TyfsIconGlyph.close,
                      size: 18,
                      color: tokens.inkMuted,
                    ),
                  ),
                ],
              ),
              Text(
                'Current email: ${widget.currentEmail}',
                style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                _ModalErrorBanner(
                  key: const Key('account_change_email_error'),
                  message: _error!,
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('account_new_email_field'),
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  labelText: 'New email address',
                  hintText: 'you@domain.com',
                  filled: true,
                  fillColor: tokens.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: tokens.border),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('account_email_current_password_field'),
                controller: _passwordCtrl,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Current password',
                  filled: true,
                  fillColor: tokens.surface,
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                    ),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: tokens.border),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('account_change_email_save'),
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.accent,
                    foregroundColor: tokens.onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _saving ? 'Updating...' : 'Update email',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChangePasswordModal extends ConsumerStatefulWidget {
  const _ChangePasswordModal();

  @override
  ConsumerState<_ChangePasswordModal> createState() =>
      _ChangePasswordModalState();
}

class _ChangePasswordModalState extends ConsumerState<_ChangePasswordModal> {
  final TextEditingController _currentCtrl = TextEditingController();
  final TextEditingController _newCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_currentCtrl.text.isEmpty) {
      setState(() => _error = 'Enter your current password.');
      return;
    }
    final passErr = AuthCrypto.validatePassword(_newCtrl.text);
    if (passErr != null) {
      setState(() => _error = passErr);
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _error = 'New passwords do not match.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await ref.read(authProvider.notifier).changePassword(
          currentPassword: _currentCtrl.text,
          newPassword: _newCtrl.text,
        );
    if (!mounted) return;
    final st = ref.read(authProvider);
    ref.read(authProvider.notifier).clearMessages();
    if (ok) {
      Navigator.of(context).pop(st.infoMessage ?? 'Password updated.');
    } else {
      setState(() {
        _saving = false;
        _error = st.errorMessage ?? 'Could not update password.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final eval = AuthCrypto.evaluatePasswordStrength(_newCtrl.text);
    final strength = eval.score;
    final strengthLabel = eval.label;
    final strengthColor = tokens.isMinimal
        ? switch (strength) {
            1 => tokens.danger,
            2 => tokens.inkMuted,
            3 => tokens.secondaryAccent,
            _ => tokens.ink,
          }
        : switch (strength) {
            1 => tokens.danger,
            2 => tokens.sunnyYellow,
            3 => SkiftPalette.iceCyan,
            _ => const Color(0xFF4ADE80),
          };

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        key: const Key('account_change_password_sheet'),
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
        decoration: BoxDecoration(
          color: context.modalSheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Change password',
                        style: context.text.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed:
                          _saving ? null : () => Navigator.of(context).pop(),
                      icon: TyfsIcon(
                        TyfsIconGlyph.close,
                        size: 18,
                        color: tokens.inkMuted,
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  _ModalErrorBanner(
                    key: const Key('account_change_password_error'),
                    message: _error!,
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  key: const Key('account_current_password_field'),
                  controller: _currentCtrl,
                  obscureText: _obscureCurrent,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Current password',
                    filled: true,
                    fillColor: tokens.surface,
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureCurrent = !_obscureCurrent),
                      icon: Icon(
                        _obscureCurrent
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 19,
                      ),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('account_new_password_field'),
                  controller: _newCtrl,
                  obscureText: _obscureNew,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: InputDecoration(
                    labelText: 'New password (8+ chars, letters & numbers)',
                    filled: true,
                    fillColor: tokens.surface,
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureNew = !_obscureNew),
                      icon: Icon(
                        _obscureNew
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 19,
                      ),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                  ),
                ),
                if (_newCtrl.text.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 1; i <= 4; i++) ...[
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: i <= strength
                                  ? strengthColor
                                  : tokens.border,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                        if (i < 4) const SizedBox(width: 5),
                      ],
                      const SizedBox(width: 10),
                      Text(
                        strengthLabel,
                        style: SkiftTheme.mono(
                          color: strengthColor,
                          size: 9.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  key: const Key('account_confirm_password_field'),
                  controller: _confirmCtrl,
                  obscureText: _obscureNew,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Confirm new password',
                    filled: true,
                    fillColor: tokens.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('account_change_password_save'),
                    onPressed: _saving ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.accent,
                      foregroundColor: tokens.onAccent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      _saving ? 'Updating...' : 'Update password',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CloudBackupsModal extends ConsumerStatefulWidget {
  const _CloudBackupsModal({required this.session});

  final AuthSession session;

  @override
  ConsumerState<_CloudBackupsModal> createState() => _CloudBackupsModalState();
}

class _CloudBackupsModalState extends ConsumerState<_CloudBackupsModal> {
  final TextEditingController _labelCtrl = TextEditingController();
  List<CloudBackupSummary> _backups = const <CloudBackupSummary>[];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchBackups();
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchBackups() async {
    final service = ref.read(cloudSyncServiceProvider);
    final activeSession = ref.read(authProvider).session ?? widget.session;
    if (!service.canSyncSession(activeSession)) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error =
              'Cloud snapshots require a signed-in Skift Cloud account.';
        });
      }
      return;
    }
    try {
      final list = await ref.read(authProvider.notifier).listCloudBackups();
      if (!mounted) return;
      setState(() {
        _backups = list;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load cloud snapshots.';
      });
    }
  }

  Future<void> _createBackup() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final label = _labelCtrl.text.trim().isEmpty
          ? 'Snapshot ${DateTime.now().month}/${DateTime.now().day}'
          : _labelCtrl.text.trim();
      final created = await ref
          .read(authProvider.notifier)
          .createCloudBackup(label: label);
      if (!mounted) return;
      _labelCtrl.clear();
      setState(() {
        _busy = false;
        _backups = [created, ..._backups];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is SkiftAuthException
            ? e.message
            : 'Could not create cloud snapshot.';
      });
    }
  }

  Future<void> _restoreBackup(CloudBackupSummary backup) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).restoreCloudBackup(backup.id);
      if (!mounted) return;
      Navigator.of(context).pop('Restored cloud snapshot "${backup.label}".');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is SkiftAuthException
            ? e.message
            : 'Could not restore snapshot.';
      });
    }
  }

  Future<void> _deleteBackup(CloudBackupSummary backup) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).deleteCloudBackup(backup.id);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _backups = _backups.where((b) => b.id != backup.id).toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not delete snapshot.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final activeSession = ref.watch(authProvider).session ?? widget.session;
    final canSync =
        ref.read(cloudSyncServiceProvider).canSyncSession(activeSession);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        key: const Key('account_cloud_backups_sheet'),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        decoration: BoxDecoration(
          color: context.modalSheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Cloud snapshots',
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: TyfsIcon(
                      TyfsIconGlyph.close,
                      size: 18,
                      color: tokens.inkMuted,
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                _ModalErrorBanner(message: _error!),
              ],
              if (canSync) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('cloud_backup_label_field'),
                        controller: _labelCtrl,
                        decoration: InputDecoration(
                          hintText: 'Snapshot label (optional)',
                          filled: true,
                          fillColor: tokens.surface,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: tokens.border),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('cloud_backup_create_button'),
                      onPressed: _busy ? null : _createBackup,
                      style: FilledButton.styleFrom(
                        backgroundColor: tokens.accent,
                        foregroundColor: tokens.onAccent,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Save',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Flexible(
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _backups.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                canSync
                                    ? 'No cloud snapshots yet. Create one above to back up your library & FX presets.'
                                    : 'Sign in with a Skift Cloud account to store cloud snapshots.',
                                textAlign: TextAlign.center,
                                style: context.text.bodySmall?.copyWith(
                                  color: tokens.inkMuted,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: _backups.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final item = _backups[idx];
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: tokens.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: tokens.border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.label,
                                            style: context.text.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${item.likedCount} liked · ${item.presetsCount} presets · ${item.radioCount} radio',
                                            style: context.text.bodySmall
                                                ?.copyWith(
                                              color: tokens.inkMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _restoreBackup(item),
                                      child: const Text('Restore'),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete snapshot',
                                      onPressed: _busy
                                          ? null
                                          : () => _deleteBackup(item),
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: tokens.danger,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModalErrorBanner extends StatelessWidget {
  const _ModalErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final danger = context.tokens.danger;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: danger.withAlpha(24),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: danger.withAlpha(110)),
      ),
      child: Text(
        message,
        style: context.text.bodySmall?.copyWith(
          color: danger,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
