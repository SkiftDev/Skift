import 'dart:async';
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_models.dart';
import '../../core/local/local_profile_avatar_storage.dart';
import '../../core/models/profile_avatars.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/tyfs_widgets.dart';

/// First-login and account settings profile icon chooser.
class ProfileAvatarPickerSheet extends ConsumerStatefulWidget {
  const ProfileAvatarPickerSheet({
    super.key,
    this.initialAvatarUrl,
    this.allowSkip = true,
  });

  final String? initialAvatarUrl;
  final bool allowSkip;

  static const String _kPromptSeenPrefix = 'larrbi_avatar_picker_seen_v1_';

  /// Returns `true` when [user] is logging in for the first time and has not
  /// yet chosen a bundled Skift character or completed the avatar prompt.
  static Future<bool> shouldPromptForUser(SkiftUser? user) async {
    if (user == null) return false;
    if (SkiftProfileAvatars.isPresetUri(user.avatarUrl)) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('$_kPromptSeenPrefix${user.id}') != true;
    } catch (_) {
      return true;
    }
  }

  /// Marks the first-login avatar prompt as completed for [userId] so future
  /// sign-ins do not re-prompt the user.
  static Future<void> markPromptedForUser(String userId) async {
    final cleaned = userId.trim();
    if (cleaned.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('$_kPromptSeenPrefix$cleaned', true);
    } catch (_) {}
  }

  static Future<String?> show(
    BuildContext context, {
    String? initialAvatarUrl,
    bool allowSkip = true,
  }) {
    return Navigator.of(context, rootNavigator: true).push<String?>(
      PageRouteBuilder<String?>(
        opaque: false,
        barrierDismissible: true,
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (routeContext, animation, __) => _LiquidAvatarPickerModal(
          animation: animation,
          initialAvatarUrl: initialAvatarUrl,
          allowSkip: allowSkip,
        ),
        // Do not wrap the BackdropFilter in a route-level FadeTransition: an
        // OpacityLayer isolates BackdropFilter from the underlying route until
        // opacity reaches 1.0, causing a visible delay before the blur covers
        // the Settings header behind the modal.
        transitionsBuilder: (_, __, ___, child) => child,
      ),
    );
  }

  @override
  ConsumerState<ProfileAvatarPickerSheet> createState() =>
      _ProfileAvatarPickerSheetState();
}

/// Edge-to-edge modal route wrapper rendering a full-screen liquid-glass blur
/// backdrop (extending behind the top status bar / notification center) above
/// [ProfileAvatarPickerSheet].
class _LiquidAvatarPickerModal extends StatefulWidget {
  const _LiquidAvatarPickerModal({
    required this.animation,
    required this.initialAvatarUrl,
    required this.allowSkip,
  });

  final Animation<double> animation;
  final String? initialAvatarUrl;
  final bool allowSkip;

  @override
  State<_LiquidAvatarPickerModal> createState() =>
      _LiquidAvatarPickerModalState();
}

class _LiquidAvatarPickerModalState extends State<_LiquidAvatarPickerModal> {
  late final CurvedAnimation _curved;
  late final Animation<Offset> _sheetSlide;

  @override
  void initState() {
    super.initState();
    _curved = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _sheetSlide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(_curved);
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final sheet = ProfileAvatarPickerSheet(
      initialAvatarUrl: widget.initialAvatarUrl,
      allowSkip: widget.allowSkip,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Full-bleed liquid glass blur covering top status bar / notification
            // center and entire background behind the sheet. Animated directly
            // via blur sigma + tint alpha with no ancestor Opacity/FadeTransition
            // so the blur engages immediately over the underlying Settings bar.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (widget.allowSkip && Navigator.of(context).canPop()) {
                    Navigator.of(context).pop<String?>(null);
                  }
                },
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: _curved,
                    builder: (context, _) {
                      final t = reduceMotion
                          ? (widget.animation.status == AnimationStatus.reverse
                              ? 0.0
                              : 1.0)
                          : _curved.value.clamp(0.0, 1.0);
                      final sigma = 24.0 * t;
                      return BackdropFilter(
                        key: const Key('avatar_picker_liquid_backdrop'),
                        filter: ImageFilter.blur(
                          sigmaX: sigma,
                          sigmaY: sigma,
                          tileMode: TileMode.clamp,
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: isDark
                                  ? [
                                      tokens.accent.withAlpha((36 * t).round()),
                                      const Color(0xFF120F1A)
                                          .withAlpha((132 * t).round()),
                                      const Color(0xFF0A090E)
                                          .withAlpha((182 * t).round()),
                                    ]
                                  : [
                                      Colors.white
                                          .withAlpha((140 * t).round()),
                                      const Color(0xFFF3EDF9)
                                          .withAlpha((158 * t).round()),
                                      const Color(0xFFEAE3F2)
                                          .withAlpha((176 * t).round()),
                                    ],
                              stops: const [0.0, 0.35, 1.0],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: reduceMotion
                  ? sheet
                  : FadeTransition(
                      opacity: _curved,
                      child: SlideTransition(
                        position: _sheetSlide,
                        child: sheet,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileAvatarPickerSheetState
    extends ConsumerState<ProfileAvatarPickerSheet> {
  late String _selectedToken;
  String? _localPhotoUri;
  String? _stagedLocalPath;
  bool _pickingLocal = false;
  bool _saving = false;

  String get _initial => (widget.initialAvatarUrl ?? '').trim();

  String get _providerPhotoUrl {
    final userUrl = (ref.read(authProvider).user?.avatarUrl ?? '').trim();
    if (userUrl.isNotEmpty &&
        !SkiftProfileAvatars.isPresetUri(userUrl) &&
        !SkiftProfileAvatars.isLocalFileUri(userUrl)) {
      return userUrl;
    }
    if (_initial.isNotEmpty &&
        !SkiftProfileAvatars.isPresetUri(_initial) &&
        !SkiftProfileAvatars.isLocalFileUri(_initial)) {
      return _initial;
    }
    return '';
  }

  bool get _hasProviderPhoto => _providerPhotoUrl.isNotEmpty;

  bool get _usingLocalPhoto => SkiftProfileAvatars.isLocalFileUri(_selectedToken);

  @override
  void initState() {
    super.initState();
    final savedLocal =
        (ref.read(appSettingsProvider).localAvatarPath ?? '').trim();
    if (SkiftProfileAvatars.isLocalFileUri(_initial)) {
      _localPhotoUri = _initial;
    } else if (savedLocal.isNotEmpty) {
      _localPhotoUri = SkiftProfileAvatars.localFileUriForPath(savedLocal);
    }

    if (SkiftProfileAvatars.isLocalFileUri(_initial)) {
      _selectedToken = _initial;
    } else if (_hasProviderPhoto && _initial == _providerPhotoUrl) {
      _selectedToken = _initial;
    } else if (SkiftProfileAvatars.fromUri(_initial) != null) {
      _selectedToken = _initial;
    } else {
      _selectedToken = SkiftProfileAvatars.catalog.first.uri;
    }
  }

  @override
  void dispose() {
    if (_stagedLocalPath != null) {
      unawaited(LocalProfileAvatarStorage.deleteManagedFile(_stagedLocalPath));
    }
    super.dispose();
  }

  SkiftProfileAvatar? get _selectedPreset =>
      SkiftProfileAvatars.fromUri(_selectedToken);

  Future<void> _pickLocalPhoto() async {
    if (_saving || _pickingLocal) return;
    JiggFeedback.playTap(ref);
    setState(() => _pickingLocal = true);
    try {
      final path = await LocalProfileAvatarStorage.pickAndStore();
      if (!mounted) return;
      if (path != null && path.trim().isNotEmpty) {
        final previousStaged = _stagedLocalPath;
        final uri = SkiftProfileAvatars.localFileUriForPath(path);
        setState(() {
          _stagedLocalPath = path;
          _localPhotoUri = uri;
          _selectedToken = uri;
        });
        if (previousStaged != null && previousStaged != path) {
          unawaited(
            LocalProfileAvatarStorage.deleteManagedFile(previousStaged),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _pickingLocal = false);
    }
  }

  Future<void> _confirmSelection() async {
    if (_saving) return;
    JiggFeedback.playTap(ref);
    setState(() => _saving = true);

    final targetUrl = _selectedToken;
    final user = ref.read(authProvider).user;
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    final bool saved;
    if (SkiftProfileAvatars.isLocalFileUri(targetUrl)) {
      // Strictly local-only: persist path on this device with zero upload.
      final localPath = SkiftProfileAvatars.localFilePathForUri(targetUrl);
      saved = await settingsCtrl.setLocalAvatarPath(localPath);
      if (saved) _stagedLocalPath = null;
    } else {
      await settingsCtrl.setLocalAvatarPath(null);
      if (user == null) {
        saved = await settingsCtrl.setGuestAvatarUri(
          targetUrl.isEmpty ? null : targetUrl,
        );
      } else if (targetUrl == (user.avatarUrl ?? '').trim()) {
        saved = true;
      } else {
        saved =
            await ref.read(authProvider.notifier).updateAvatarUrl(targetUrl);
      }
    }
    if (!mounted) return;
    if (!saved) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your icon. Please try again.'),
        ),
      );
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop<String?>(targetUrl);
  }

  void _skip() {
    if (_saving) return;
    JiggFeedback.playTap(ref);
    Navigator.of(context).pop<String?>(null);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final user = ref.watch(authProvider.select((s) => s.user));
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 200);
    final isGuest = user == null;
    final selectedPreset = _selectedPreset;
    final usingLocalPhoto = _usingLocalPhoto;
    final usingDefaultGuest = isGuest && _selectedToken.isEmpty;
    final providerPhotoUrl = _providerPhotoUrl;
    final usingPhoto =
        !isGuest && providerPhotoUrl.isNotEmpty && _selectedToken == providerPhotoUrl;
    final providerName = user?.provider.displayName ?? 'Account';
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return Container(
      key: const Key('profile_avatar_picker_sheet'),
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: context.modalSheetColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Row(
                children: [
                  TyfsAvatarBadge(
                    key: const Key('avatar_picker_live_preview'),
                    size: 64,
                    initials: user?.initials,
                    imageUrl: _selectedToken.isEmpty ? null : _selectedToken,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Choose your profile icon',
                          style: context.text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.35,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          usingLocalPhoto
                              ? 'Local device photo · Saved on this device only'
                              : usingPhoto
                                  ? 'Keep your $providerName photo'
                                  : usingDefaultGuest
                                      ? 'Default Guest Icon · Classic Skift look'
                                      : '${selectedPreset?.name ?? 'Skift Character'} · ${selectedPreset?.tagline ?? 'Pick a character'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: tokens.inkMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: tokens.border.withAlpha(150)),
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 520 ? 5 : 3;
                  return ListView(
                    key: const Key('avatar_picker_scroll_view'),
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                    physics: SkiftScrollPhysics.sheet,
                    shrinkWrap: true,
                    children: [
                      if (!kIsWeb) ...[
                        _LocalPhotoOptionTile(
                          localPhotoUri: _localPhotoUri,
                          selected: usingLocalPhoto,
                          picking: _pickingLocal,
                          animDuration: animDuration,
                          onTap: () {
                            if (_localPhotoUri != null && !usingLocalPhoto) {
                              JiggFeedback.playTap(ref);
                              setState(() => _selectedToken = _localPhotoUri!);
                            } else {
                              _pickLocalPhoto();
                            }
                          },
                          onChangePhoto: _pickLocalPhoto,
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (isGuest) ...[
                        _GuestDefaultOptionTile(
                          selected: usingDefaultGuest,
                          animDuration: animDuration,
                          onTap: () {
                            JiggFeedback.playTap(ref);
                            setState(() => _selectedToken = '');
                          },
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'OR PICK A SKIFT CHARACTER',
                          style: SkiftTheme.mono(
                            color: tokens.inkMuted,
                            size: 9.5,
                            weight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ] else if (providerPhotoUrl.isNotEmpty) ...[
                        _ProviderPhotoOptionTile(
                          photoUrl: providerPhotoUrl,
                          providerName: providerName,
                          initials: user.initials,
                          selected: usingPhoto,
                          animDuration: animDuration,
                          onTap: () {
                            JiggFeedback.playTap(ref);
                            setState(
                              () => _selectedToken = providerPhotoUrl,
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'OR PICK A SKIFT CHARACTER',
                          style: SkiftTheme.mono(
                            color: tokens.inkMuted,
                            size: 9.5,
                            weight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ] else if (!kIsWeb) ...[
                        const SizedBox(height: 4),
                        Text(
                          'OR PICK A SKIFT CHARACTER',
                          style: SkiftTheme.mono(
                            color: tokens.inkMuted,
                            size: 9.5,
                            weight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: SkiftProfileAvatars.catalog.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.84,
                        ),
                        itemBuilder: (context, index) {
                          final avatar = SkiftProfileAvatars.catalog[index];
                          final selected = _selectedToken == avatar.uri;
                          return _CharacterAvatarTile(
                            avatar: avatar,
                            selected: selected,
                            animDuration: animDuration,
                            onTap: () {
                              JiggFeedback.playTap(ref);
                              setState(() => _selectedToken = avatar.uri);
                            },
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
              decoration: BoxDecoration(
                color: context.modalSheetColor,
                border: Border(
                  top: BorderSide(color: tokens.border.withAlpha(140)),
                ),
              ),
              child: Row(
                children: [
                  if (widget.allowSkip) ...[
                    Semantics(
                      button: true,
                      label: 'Skip profile icon selection',
                      child: GestureDetector(
                        key: const Key('avatar_picker_skip_button'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _saving ? null : _skip,
                        child: Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Text(
                            'Skip',
                            style: context.text.titleSmall?.copyWith(
                              color: tokens.inkMuted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Confirm profile icon',
                      child: GestureDetector(
                        key: const Key('avatar_picker_confirm_button'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _saving ? null : _confirmSelection,
                        child: Container(
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tokens.accent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: _saving
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: tokens.onAccent,
                                  ),
                                )
                              : Text(
                                  usingLocalPhoto
                                      ? 'Use Device Photo'
                                      : usingPhoto
                                          ? 'Use $providerName Photo'
                                          : usingDefaultGuest
                                              ? 'Use Default Icon'
                                              : 'Use ${selectedPreset?.name ?? 'Icon'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.titleSmall?.copyWith(
                                    color: tokens.onAccent,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalPhotoOptionTile extends StatelessWidget {
  const _LocalPhotoOptionTile({
    required this.localPhotoUri,
    required this.selected,
    required this.picking,
    required this.animDuration,
    required this.onTap,
    required this.onChangePhoto,
  });

  final String? localPhotoUri;
  final bool selected;
  final bool picking;
  final Duration animDuration;
  final VoidCallback onTap;
  final VoidCallback onChangePhoto;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasPhoto = (localPhotoUri ?? '').trim().isNotEmpty;
    final checkInk = tokens.accent.computeLuminance() > 0.58
        ? const Color(0xFF0E0E12)
        : Colors.white;

    return Semantics(
      button: true,
      selected: selected,
      label: hasPhoto ? 'Use Device Photo' : 'Choose Photo from Device',
      child: GestureDetector(
        key: const Key('avatar_picker_local_photo_option'),
        behavior: HitTestBehavior.opaque,
        onTap: picking ? null : onTap,
        child: AnimatedContainer(
          duration: animDuration,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? tokens.accent.withAlpha(isDark ? 24 : 16)
                : tokens.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? tokens.accent : tokens.border,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Row(
            children: [
              if (hasPhoto)
                TyfsAvatarBadge(size: 46, imageUrl: localPhotoUri)
              else
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tokens.accent.withAlpha(isDark ? 28 : 20),
                  ),
                  child: picking
                      ? Padding(
                          padding: const EdgeInsets.all(13),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.accent,
                          ),
                        )
                      : Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 22,
                          color: tokens.accent,
                        ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasPhoto ? 'Your Device Photo' : 'Choose Photo from Device',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Local only · Never uploaded',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasPhoto) ...[
                GestureDetector(
                  key: const Key('avatar_picker_local_photo_change'),
                  behavior: HitTestBehavior.opaque,
                  onTap: picking ? null : onChangePhoto,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withAlpha(18)
                          : Colors.black.withAlpha(12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Change',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: animDuration,
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: selected ? tokens.accent : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? tokens.accent : tokens.border,
                      width: 1.5,
                    ),
                  ),
                  child: selected
                      ? Icon(Icons.check_rounded, size: 14, color: checkInk)
                      : null,
                ),
              ] else
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: tokens.inkMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuestDefaultOptionTile extends StatelessWidget {
  const _GuestDefaultOptionTile({
    required this.selected,
    required this.animDuration,
    required this.onTap,
  });

  final bool selected;
  final Duration animDuration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final checkInk = tokens.accent.computeLuminance() > 0.58
        ? const Color(0xFF0E0E12)
        : Colors.white;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Use Default Guest Icon',
      child: GestureDetector(
        key: const Key('avatar_picker_guest_default_option'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: animDuration,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? tokens.accent.withAlpha(isDark ? 24 : 16)
                : tokens.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? tokens.accent : tokens.border,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Row(
            children: [
              const TyfsAvatarBadge(size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Default Guest Icon',
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Classic Skift guest badge',
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: animDuration,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: selected ? tokens.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? tokens.accent : tokens.border,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? Icon(Icons.check_rounded, size: 14, color: checkInk)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderPhotoOptionTile extends StatelessWidget {
  const _ProviderPhotoOptionTile({
    required this.photoUrl,
    required this.providerName,
    required this.initials,
    required this.selected,
    required this.animDuration,
    required this.onTap,
  });

  final String photoUrl;
  final String providerName;
  final String initials;
  final bool selected;
  final Duration animDuration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final checkInk = tokens.accent.computeLuminance() > 0.58
        ? const Color(0xFF0E0E12)
        : Colors.white;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Use $providerName Profile Picture',
      child: GestureDetector(
        key: const Key('avatar_picker_photo_option'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: animDuration,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? tokens.accent.withAlpha(isDark ? 24 : 16)
                : tokens.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? tokens.accent : tokens.border,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Row(
            children: [
              TyfsAvatarBadge(
                size: 46,
                initials: initials,
                imageUrl: photoUrl,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Use $providerName Profile Picture',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Keep your existing account photo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: animDuration,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: selected ? tokens.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? tokens.accent : tokens.border,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? Icon(Icons.check_rounded, size: 14, color: checkInk)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CharacterAvatarTile extends StatelessWidget {
  const _CharacterAvatarTile({
    required this.avatar,
    required this.selected,
    required this.animDuration,
    required this.onTap,
  });

  final SkiftProfileAvatar avatar;
  final bool selected;
  final Duration animDuration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final checkInk = tokens.accent.computeLuminance() > 0.58
        ? const Color(0xFF0E0E12)
        : Colors.white;

    return Semantics(
      button: true,
      selected: selected,
      label: '${avatar.name} profile icon',
      child: GestureDetector(
        key: Key('avatar_picker_option_${avatar.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: animDuration,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(8, 9, 8, 7),
          decoration: BoxDecoration(
            color: selected
                ? tokens.accent.withAlpha(isDark ? 24 : 16)
                : tokens.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? tokens.accent : tokens.border,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? tokens.accent
                                : avatar.backdropColor.withAlpha(140),
                            width: selected ? 2.2 : 1.2,
                          ),
                        ),
                        child: ClipOval(
                          child: ColoredBox(
                            color: avatar.backdropColor,
                            child: Image.asset(
                              avatar.assetPath,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (selected)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: tokens.accent,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: tokens.sheet,
                              width: 1.8,
                            ),
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: checkInk,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                avatar.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium?.copyWith(
                  fontSize: 11.2,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? tokens.ink : tokens.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
