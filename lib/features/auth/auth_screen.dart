import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_crypto.dart';
import '../../core/auth/auth_models.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/pill_glide_indicator.dart';
import '../onboarding/intro_artwork.dart';
import '../profile/profile_avatar_picker_sheet.dart';
import 'widgets/auth_brand_artwork.dart';
import 'widgets/auth_motion_hero.dart';

/// Active form mode inside [AuthScreen].
enum AuthMode {
  signIn,
  signUp,
}

/// Full-page, precision-engineered Sign In & Sign Up section for Skift:
/// - Full-screen studio canvas (edge-to-edge editorial flow on mobile;
///   two-column split showcase + auth workspace on tablets & desktop)
/// - Adapts natively across Standard Dark, Standard Light, Minimal Dark
///   (pure obsidian & crisp white), and Minimal Light (gallery white & jet black)
///   while preserving the original full-color Skift brand logo
/// - Latest intro motion artwork and kinetic headlines synced across all 3
///   content slides (excluding the onboarding UI selector slide)
/// - Crisp rectangular controls throughout (`6px–10px` radii, zero pills/circles)
/// - Rectangular sliding-plate segmented switcher (`Sign In` / `Sign Up`)
/// - 3-column rectangular quick-connect OAuth buttons (Google, Facebook, Spotify)
/// - Dense focus-ring inputs with inline password-reset link & live rectangular
///   password strength meter
/// - Full-width recessed architectural footer bar for instant mode toggling
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    super.key,
    this.initialMode = AuthMode.signIn,
    this.onAuthenticated,
    this.isModalOverlay = false,
  });

  final AuthMode initialMode;
  final VoidCallback? onAuthenticated;

  /// Kept for constructor compatibility; [AuthScreen.show] opens the full
  /// dedicated login/register page rather than a floating pop-up modal.
  final bool isModalOverlay;

  static Future<bool?> show(
    BuildContext context, {
    AuthMode initialMode = AuthMode.signIn,
  }) {
    return Navigator.of(context, rootNavigator: true).push<bool>(
      PageRouteBuilder<bool>(
        opaque: true,
        barrierDismissible: false,
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 210),
        pageBuilder: (_, __, ___) => AuthScreen(
          initialMode: initialMode,
          isModalOverlay: false,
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
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen>
    with SingleTickerProviderStateMixin {
  late AuthMode _mode;
  late int _activeSlide;
  bool _reduceMotionActive = false;

  /// Matches [IntroArtwork.period] from `SkiftIntroScreen` to drive the
  /// animated studio artwork across login and registration slides.
  late final AnimationController _ambientCtrl;

  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String? _localValidationError;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _activeSlide = widget.initialMode == AuthMode.signUp ? 1 : 0;

    _ambientCtrl = AnimationController(
      vsync: this,
      duration: IntroArtwork.period,
    );
    _passwordCtrl.addListener(_onPasswordChanged);

    final initialReduce = ref.read(appSettingsProvider).reduceMotion;
    _reduceMotionActive = initialReduce;
    if (initialReduce) {
      _ambientCtrl.value = 0.2;
    } else {
      _ambientCtrl.repeat();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(authProvider.notifier).clearMessages();
      }
    });
  }

  void _syncReduceMotion(bool reduceMotion) {
    if (_reduceMotionActive == reduceMotion) return;
    _reduceMotionActive = reduceMotion;
    if (reduceMotion) {
      _ambientCtrl.stop();
      _ambientCtrl.value = 0.2;
    } else if (!_ambientCtrl.isAnimating) {
      _ambientCtrl.repeat();
    }
  }

  void _onSlideChanged(int index) {
    final clamped = index.clamp(0, kAuthIntroSlides.length - 1);
    if (_activeSlide == clamped) return;
    if (!_reduceMotionActive) {
      _ambientCtrl.value = 0.0;
    }
    setState(() => _activeSlide = clamped);
  }

  void _onPasswordChanged() {
    if (_mode == AuthMode.signUp && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    _passwordCtrl.removeListener(_onPasswordChanged);
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  void _closePage() {
    JiggFeedback.playTap(ref);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(false);
    }
  }

  void _switchMode(AuthMode target) {
    if (_mode == target) return;
    JiggFeedback.playTap(ref);
    ref.read(authProvider.notifier).clearMessages();
    setState(() {
      _mode = target;
      _localValidationError = null;
    });
  }

  Future<void> _submitEmailForm() async {
    FocusScope.of(context).unfocus();
    JiggFeedback.playTap(ref);
    ref.read(authProvider.notifier).clearMessages();

    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (_mode == AuthMode.signUp) {
      final firstName =
          _firstNameCtrl.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      final lastName =
          _lastNameCtrl.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (firstName.isEmpty) {
        setState(() => _localValidationError = 'Enter your first name.');
        return;
      }
      if (lastName.isEmpty) {
        setState(() => _localValidationError = 'Enter your last name.');
        return;
      }
      final fullName = '$firstName $lastName';
      final nameErr = AuthCrypto.validateFullName(fullName);
      if (nameErr != null) {
        setState(() => _localValidationError = nameErr);
        return;
      }
      final emailErr = AuthCrypto.validateSignUpEmail(email);
      if (emailErr != null) {
        setState(() => _localValidationError = emailErr);
        return;
      }
      final passErr = AuthCrypto.validatePassword(password);
      if (passErr != null) {
        setState(() => _localValidationError = passErr);
        return;
      }
      if (_confirmPasswordCtrl.text != password) {
        setState(() => _localValidationError = 'Passwords do not match.');
        return;
      }
      setState(() => _localValidationError = null);

      final ok = await ref.read(authProvider.notifier).signUpWithEmail(
            fullName: fullName,
            firstName: firstName,
            lastName: lastName,
            email: email,
            password: password,
          );
      if (!mounted) return;
      if (ok) {
        await _promptAvatarOnFirstLoginIfNeeded();
        if (!mounted) return;
        _completeAuth();
      } else if (ref.read(authProvider).infoMessage != null) {
        // Email verification link sent: switch cleanly to Sign In while keeping
        // the verification info banner visible.
        setState(() {
          _mode = AuthMode.signIn;
          _activeSlide = 0;
          _passwordCtrl.clear();
          _confirmPasswordCtrl.clear();
          _localValidationError = null;
        });
      }
      return;
    }

    final emailErr = AuthCrypto.validateEmail(email);
    if (emailErr != null) {
      setState(() => _localValidationError = emailErr);
      return;
    }
    if (password.isEmpty) {
      setState(() => _localValidationError = 'Enter your password.');
      return;
    }
    setState(() => _localValidationError = null);

    final ok = await ref.read(authProvider.notifier).signInWithEmail(
          email: email,
          password: password,
        );
    if (ok && mounted) {
      await _promptAvatarOnFirstLoginIfNeeded();
      if (!mounted) return;
      _completeAuth();
    }
  }

  Future<void> _signInWithProvider(AuthProviderType provider) async {
    FocusScope.of(context).unfocus();
    JiggFeedback.playTap(ref);
    setState(() => _localValidationError = null);
    final ok =
        await ref.read(authProvider.notifier).signInWithProvider(provider);
    if (!mounted) return;
    if (ok) {
      await _promptAvatarOnFirstLoginIfNeeded();
      if (!mounted) return;
      _completeAuth();
      return;
    }

    final pendingLink = ref.read(authProvider).pendingFacebookLink;
    if (provider == AuthProviderType.facebook && pendingLink != null) {
      final linked = await _showCompactSubDialog<bool>(
        context: context,
        barrierLabel: 'Dismiss Facebook account link',
        child: _ConnectFacebookDialog(pendingLink: pendingLink),
      );
      if (!mounted) return;
      if (linked == true) {
        await _promptAvatarOnFirstLoginIfNeeded();
        if (!mounted) return;
        _completeAuth();
      } else {
        ref.read(authProvider.notifier).clearPendingFacebookLink();
      }
    }
  }

  Future<void> _promptAvatarOnFirstLoginIfNeeded() async {
    final signedInUser = ref.read(authProvider).user;
    if (signedInUser == null) return;
    final shouldPrompt =
        await ProfileAvatarPickerSheet.shouldPromptForUser(signedInUser);
    if (!shouldPrompt || !mounted) return;
    await ProfileAvatarPickerSheet.show(
      context,
      initialAvatarUrl: signedInUser.avatarUrl,
    );
    await ProfileAvatarPickerSheet.markPromptedForUser(signedInUser.id);
  }

  void _completeAuth() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
    if (widget.onAuthenticated != null) {
      widget.onAuthenticated!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  void _openForgotPasswordDialog() {
    JiggFeedback.playTap(ref);
    _showCompactSubDialog<void>(
      context: context,
      barrierLabel: 'Dismiss password reset',
      child: _ForgotPasswordDialog(
        initialEmail: _emailCtrl.text.trim(),
      ),
    );
  }

  static Future<T?> _showCompactSubDialog<T>({
    required BuildContext context,
    required String barrierLabel,
    required Widget child,
  }) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: barrierLabel,
      barrierColor: Colors.black.withAlpha(150),
      transitionDuration: const Duration(milliseconds: 190),
      pageBuilder: (_, __, ___) => child,
      transitionBuilder: (_, anim, __, dialogChild) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: dialogChild,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final minimalSetting = ref.watch(
      appSettingsProvider.select((s) => s.minimalColorScheme),
    );
    _syncReduceMotion(reduceMotion);

    final palette = AuthSurfacePalette.resolve(
      context,
      minimalOverride: minimalSetting,
    );

    final activeError = _localValidationError ?? auth.errorMessage;
    final infoMessage = auth.infoMessage;
    final strength = _mode == AuthMode.signUp
        ? AuthCrypto.evaluatePasswordStrength(_passwordCtrl.text)
        : null;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!auth.isLoading) _closePage();
        },
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: palette.canvas,
                systemNavigationBarIconBrightness: Brightness.dark,
              ),
        child: Scaffold(
          key: const Key('auth_screen'),
          backgroundColor: palette.canvas,
          resizeToAvoidBottomInset: true,
          body: Stack(
            children: [
              // Layer 1: Full-viewport studio lighting & subtle architectural grid
              Positioned.fill(
                child: IgnorePointer(
                  child: reduceMotion
                      ? AuthRibbonBackdrop(
                          phase: 0.4,
                          isDark: palette.isDark,
                          isMinimal: palette.isMinimal,
                          palette: palette,
                        )
                      : AnimatedBuilder(
                          animation: _ambientCtrl,
                          builder: (_, __) => AuthRibbonBackdrop(
                            phase: _ambientCtrl.value * math.pi * 2,
                            isDark: palette.isDark,
                            isMinimal: palette.isMinimal,
                            palette: palette,
                          ),
                        ),
                ),
              ),

              // Layer 2: Full-bleed responsive login & registration page
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isSplit = constraints.maxWidth >= 760 ||
                        (constraints.maxWidth > constraints.maxHeight &&
                            constraints.maxWidth >= 600);
                    if (isSplit) {
                      return _buildSplitDesktopLayout(
                        context: context,
                        constraints: constraints,
                        palette: palette,
                        auth: auth,
                        reduceMotion: reduceMotion,
                        activeError: activeError,
                        infoMessage: infoMessage,
                        strength: strength,
                      );
                    }
                    return _buildFullMobileLayout(
                      context: context,
                      constraints: constraints,
                      palette: palette,
                      auth: auth,
                      reduceMotion: reduceMotion,
                      activeError: activeError,
                      infoMessage: infoMessage,
                      strength: strength,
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

  /// Wide split-pane studio layout (`>= 760px` width):
  /// Left = Full-height latest intro motion artwork & kinetic headline showcase.
  /// Right = Full-height open auth workspace directly on the main canvas.
  Widget _buildSplitDesktopLayout({
    required BuildContext context,
    required BoxConstraints constraints,
    required AuthSurfacePalette palette,
    required AuthState auth,
    required bool reduceMotion,
    required String? activeError,
    required String? infoMessage,
    required PasswordStrength? strength,
  }) {
    final isShortLandscape = constraints.maxHeight < 500;
    final rightPadH = isShortLandscape ? 18.0 : 32.0;
    final rightPadV = isShortLandscape ? 10.0 : 20.0;

    return Column(
      children: [
        _buildInlineHeaderRow(
          palette: palette,
          wide: !isShortLandscape,
          horizontalPadding: isShortLandscape ? 16.0 : 22.0,
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left Intro-Style 3D Liquid Showcase (open canvas, no card)
              Expanded(
                flex: isShortLandscape ? 10 : 11,
                child: AuthMotionHeroStage(
                  palette: palette,
                  layout: AuthHeroLayout.splitPane,
                  ambient: _ambientCtrl,
                  activeSlide: _activeSlide,
                  reduceMotion: reduceMotion,
                  isShortViewport: isShortLandscape,
                  onSlideChanged: _onSlideChanged,
                ),
              ),

              // Right Full Auth Section directly on canvas
              Expanded(
                flex: isShortLandscape ? 12 : 10,
                child: LayoutBuilder(
                  builder: (ctx, rightConstraints) {
                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: EdgeInsets.symmetric(
                        horizontal: rightPadH,
                        vertical: rightPadV,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(
                            0.0,
                            rightConstraints.maxHeight - rightPadV * 2,
                          ),
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildAuthFormSection(
                                  context: context,
                                  palette: palette,
                                  auth: auth,
                                  reduceMotion: reduceMotion,
                                  activeError: activeError,
                                  infoMessage: infoMessage,
                                  strength: strength,
                                  compactSpacing: isShortLandscape,
                                ),
                                SizedBox(height: isShortLandscape ? 12 : 18),
                                _buildBottomModeSwitchLink(
                                  context: context,
                                  palette: palette,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Full-bleed mobile studio login page (`< 760px` width):
  /// Header contents, card-free latest intro motion artwork & kinetic headline
  /// showcase, authentication form, and bottom mode switch link all sit
  /// directly inside the open main body.
  Widget _buildFullMobileLayout({
    required BuildContext context,
    required BoxConstraints constraints,
    required AuthSurfacePalette palette,
    required AuthState auth,
    required bool reduceMotion,
    required String? activeError,
    required String? infoMessage,
    required PasswordStrength? strength,
  }) {
    final isShortViewport = constraints.maxHeight < 760;
    final compactSignUpHero =
        _mode == AuthMode.signUp && constraints.maxHeight < 900;
    final heroLayout = compactSignUpHero
        ? AuthHeroLayout.mobileCompact
        : AuthHeroLayout.mobileBanner;
    final horizontalPad = constraints.maxWidth < 380 ? 18.0 : 22.0;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;
    final double heroTopOffset = keyboardOpen
        ? 4.0
        : (isShortViewport && _mode == AuthMode.signUp
            ? 0.0
            : constraints.maxHeight * 0.02);
    final double heroToFormGap = keyboardOpen
        ? 8.0
        : (compactSignUpHero
            ? constraints.maxHeight * 0.02 + 6.0
            : constraints.maxHeight * 0.03 + (isShortViewport ? 6.0 : 12.0));

    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.maxHeight,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header contents anchored at top in main body (transparent, no dark strip)
                _buildInlineHeaderRow(
                  palette: palette,
                  wide: false,
                  horizontalPadding: horizontalPad,
                ),

                // Slide animation section sits ~3% closer to the top than the form below
                AnimatedContainer(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  height: heroTopOffset,
                ),

                // Edge-to-edge card-free latest intro content showcase
                AnimatedSize(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: AuthMotionHeroStage(
                    palette: palette,
                    layout: heroLayout,
                    ambient: _ambientCtrl,
                    activeSlide: _activeSlide,
                    reduceMotion: reduceMotion,
                    isShortViewport: isShortViewport,
                    horizontalPadding: horizontalPad,
                    onSlideChanged: _onSlideChanged,
                  ),
                ),

                SizedBox(height: heroToFormGap),

                // Full Auth Form Section directly on canvas
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                      child: _buildAuthFormSection(
                        context: context,
                        palette: palette,
                        auth: auth,
                        reduceMotion: reduceMotion,
                        activeError: activeError,
                        infoMessage: infoMessage,
                        strength: strength,
                        compactSpacing: isShortViewport,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // "No account? Sign up" directly at the bottom of the sign-in page
            Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                isShortViewport ? 12 : 18,
                horizontalPad,
                isShortViewport ? 12 : 18,
              ),
              child: _buildBottomModeSwitchLink(
                context: context,
                palette: palette,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineHeaderRow({
    required AuthSurfacePalette palette,
    required bool wide,
    double horizontalPadding = 22,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? 28 : horizontalPadding,
        wide ? 14 : 10,
        wide ? 28 : horizontalPadding,
        wide ? 8 : 4,
      ),
      child: Row(
        children: [
          // Brand logo intentionally excluded from minimal theme desaturation
          SvgPicture.asset(
            context.tokens.headerBannerAsset(Theme.of(context).brightness),
            key: const Key('auth_header_brand_logo'),
            semanticsLabel: 'Skift',
            height: wide ? 24 : 22,
            fit: BoxFit.contain,
          ),
          const Spacer(),
          _RectIconButton(
            key: const Key('auth_close_button'),
            icon: Icons.close_rounded,
            tooltip: 'Close sign in',
            palette: palette,
            onTap: _closePage,
          ),
        ],
      ),
    );
  }

  Widget _buildAuthFormSection({
    required BuildContext context,
    required AuthSurfacePalette palette,
    required AuthState auth,
    required bool reduceMotion,
    required String? activeError,
    required String? infoMessage,
    required PasswordStrength? strength,
    required bool compactSpacing,
  }) {
    final gapTight = compactSpacing ? 9.0 : 11.0;
    final gapMedium = compactSpacing ? 12.0 : 15.0;
    final gapCta = compactSpacing ? 14.0 : 17.0;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compactSpacing ? 16 : 20,
        vertical: compactSpacing ? 16 : 20,
      ),
      decoration: BoxDecoration(
        color: palette.panelSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(palette.isDark ? 72 : 12),
            blurRadius: palette.isDark ? 24 : 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Concise Mode-Animated Header Copy
          AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 190),
            layoutBuilder: (currentChild, previous) {
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  ...previous,
                  if (currentChild != null) currentChild,
                ],
              );
            },
            child: Column(
              key: ValueKey<AuthMode>(_mode),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _mode == AuthMode.signIn
                      ? 'Sign in to Skift'
                      : 'Create your Skift account',
                  style: SkiftTheme.display(
                    color: palette.inkPrimary,
                    size: compactSpacing ? 19 : 21,
                    weight: FontWeight.w700,
                    height: 1.18,
                    letterSpacing: -0.5,
                    fontFamily: context.tokens.fontFamily,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _mode == AuthMode.signIn
                      ? 'Continue with a connected provider or your email.'
                      : 'Sync playlists, AutoEQ presets, and studio profiles.',
                  style: context.text.bodySmall?.copyWith(
                    color: palette.inkSecondary,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: gapMedium),

          // 2. Rectangular Sliding-Plate Segmented Mode Bar
          _AuthRectSegmentedControl(
            mode: _mode,
            palette: palette,
            reduceMotion: reduceMotion,
            onChanged: _switchMode,
          ),

          SizedBox(height: gapMedium),

          // 3. 3-Column Rectangular Social OAuth Row
          Row(
            children: [
              Expanded(
                child: _SocialRectButton(
                  key: const Key('auth_provider_google'),
                  provider: AuthProviderType.google,
                  label: 'Google',
                  palette: palette,
                  isLoading: auth.isLoading &&
                      auth.activeProviderLoading == AuthProviderType.google,
                  disabled: auth.isLoading,
                  onTap: () => _signInWithProvider(AuthProviderType.google),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SocialRectButton(
                  key: const Key('auth_provider_facebook'),
                  provider: AuthProviderType.facebook,
                  label: 'Facebook',
                  palette: palette,
                  isLoading: auth.isLoading &&
                      auth.activeProviderLoading == AuthProviderType.facebook,
                  disabled: auth.isLoading,
                  onTap: () => _signInWithProvider(AuthProviderType.facebook),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SocialRectButton(
                  key: const Key('auth_provider_spotify'),
                  provider: AuthProviderType.spotify,
                  label: 'Spotify',
                  palette: palette,
                  isLoading: auth.isLoading &&
                      auth.activeProviderLoading == AuthProviderType.spotify,
                  disabled: auth.isLoading,
                  onTap: () => _signInWithProvider(AuthProviderType.spotify),
                ),
              ),
            ],
          ),

          SizedBox(height: gapMedium),

          // 4. Hairline Divider
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 1,
                  color: palette.border,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  'OR EMAIL',
                  style: SkiftTheme.mono(
                    color: palette.inkTertiary,
                    size: 9,
                    weight: FontWeight.w600,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  height: 1,
                  color: palette.border,
                ),
              ),
            ],
          ),

          SizedBox(height: compactSpacing ? 9 : 11),

          // 5. Status Banner (Error / Info)
          if (activeError != null) ...[
            _AuthStatusBanner(
              key: const Key('auth_error_banner'),
              message: activeError,
              isError: true,
              palette: palette,
            ),
            SizedBox(height: gapTight),
          ] else if (infoMessage != null) ...[
            _AuthStatusBanner(
              key: const Key('auth_info_banner'),
              message: infoMessage,
              isError: false,
              palette: palette,
            ),
            SizedBox(height: gapTight),
          ],

          // 6. Dense Rectangular Form Fields
          AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_mode == AuthMode.signUp) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _CompactRectTextField(
                          fieldKey: const Key('auth_first_name_field'),
                          controller: _firstNameCtrl,
                          label: 'First name',
                          hint: 'Adam',
                          palette: palette,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.givenName],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _CompactRectTextField(
                          fieldKey: const Key('auth_last_name_field'),
                          controller: _lastNameCtrl,
                          label: 'Last name',
                          hint: 'William',
                          palette: palette,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.familyName],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: gapTight),
                ],
                _CompactRectTextField(
                  fieldKey: const Key('auth_email_field'),
                  controller: _emailCtrl,
                  label: 'Email address',
                  hint: 'your@skift.app',
                  icon: Icons.mail_outline_rounded,
                  keyboardType: TextInputType.emailAddress,
                  palette: palette,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                ),
                SizedBox(height: gapTight),
                _CompactRectTextField(
                  fieldKey: const Key('auth_password_field'),
                  controller: _passwordCtrl,
                  label: 'Password',
                  labelTrailing: _mode == AuthMode.signIn
                      ? _InlineActionLink(
                          key: const Key('auth_forgot_password_button'),
                          label: 'Forgot password?',
                          palette: palette,
                          disabled: auth.isLoading,
                          onTap: _openForgotPasswordDialog,
                        )
                      : null,
                  hint: _mode == AuthMode.signUp
                      ? 'Min. 8 characters'
                      : 'Enter your password',
                  icon: Icons.lock_outline_rounded,
                  obscureText: _obscurePassword,
                  palette: palette,
                  textInputAction: _mode == AuthMode.signUp
                      ? TextInputAction.next
                      : TextInputAction.done,
                  autofillHints: [
                    _mode == AuthMode.signUp
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  onSubmitted: _mode == AuthMode.signIn
                      ? (_) => _submitEmailForm()
                      : null,
                  suffix: _PasswordEyeButton(
                    key: const Key('auth_toggle_password_visibility'),
                    obscured: _obscurePassword,
                    color: palette.inkSecondary,
                    onTap: () => setState(
                      () => _obscurePassword = !_obscurePassword,
                    ),
                  ),
                ),
                if (_mode == AuthMode.signUp &&
                    strength != null &&
                    strength.score > 0) ...[
                  const SizedBox(height: 7),
                  _PasswordStrengthRow(
                    strength: strength,
                    palette: palette,
                  ),
                ],
                if (_mode == AuthMode.signUp) ...[
                  SizedBox(height: gapTight),
                  _CompactRectTextField(
                    fieldKey: const Key('auth_confirm_password_field'),
                    controller: _confirmPasswordCtrl,
                    label: 'Confirm password',
                    hint: 'Re-enter your password',
                    icon: Icons.verified_user_outlined,
                    obscureText: _obscureConfirm,
                    palette: palette,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    onSubmitted: (_) => _submitEmailForm(),
                    suffix: _PasswordEyeButton(
                      obscured: _obscureConfirm,
                      color: palette.inkSecondary,
                      onTap: () => setState(
                        () => _obscureConfirm = !_obscureConfirm,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          SizedBox(height: gapCta),

          // 7. Primary CTA Button
          _PrimaryRectButton(
            key: const Key('auth_primary_submit_button'),
            label: _mode == AuthMode.signIn ? 'Sign in' : 'Create account',
            loadingLabel: _mode == AuthMode.signIn
                ? 'Signing in...'
                : 'Creating account...',
            isLoading: auth.isLoading &&
                auth.activeProviderLoading == AuthProviderType.email,
            disabled: auth.isLoading,
            palette: palette,
            onTap: _submitEmailForm,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomModeSwitchLink({
    required BuildContext context,
    required AuthSurfacePalette palette,
  }) {
    return Center(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: const Key('auth_footer_switch_mode'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _switchMode(
            _mode == AuthMode.signIn ? AuthMode.signUp : AuthMode.signIn,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 8,
            ),
            child: RichText(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                style: context.text.bodySmall?.copyWith(
                  color: palette.inkSecondary,
                  fontSize: 13,
                ),
                children: [
                  TextSpan(
                    text: _mode == AuthMode.signIn
                        ? 'No account? '
                        : 'Have an account? ',
                  ),
                  TextSpan(
                    text: _mode == AuthMode.signIn ? 'Sign up' : 'Sign in',
                    style: TextStyle(
                      color: palette.inkPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tactile 34x34 rounded-square utility icon button (`10px` corner radius).
class _RectIconButton extends StatelessWidget {
  const _RectIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final AuthSurfacePalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(10);

    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: palette.utilityBg,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: palette.utilityBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: SizedBox(
              width: 34,
              height: 34,
              child: Center(
                child: Icon(icon, size: 17, color: palette.utilityFg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Studio segmented switcher (`Sign In` / `Sign Up`, `12px` outer track
/// radius, `9px` sliding active plate radius).
class _AuthRectSegmentedControl extends StatelessWidget {
  const _AuthRectSegmentedControl({
    required this.mode,
    required this.palette,
    required this.reduceMotion,
    required this.onChanged,
  });

  final AuthMode mode;
  final AuthSurfacePalette palette;
  final bool reduceMotion;
  final ValueChanged<AuthMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final isSignUp = mode == AuthMode.signUp;

    return Container(
      height: 40,
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: palette.segmentedTrackBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.segmentedTrackBorder),
      ),
      child: PillGlideTrack(
        count: 2,
        selectedIndex: isSignUp ? 1 : 0,
        gap: 3,
        reduceMotion: reduceMotion,
        pillDecoration: BoxDecoration(
          color: palette.segmentedActiveBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: palette.segmentedActiveBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(palette.isDark ? 65 : 14),
              blurRadius: 6,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: _RectSegmentTab(
                key: const Key('auth_tab_sign_in'),
                label: 'Sign In',
                active: !isSignUp,
                palette: palette,
                onTap: () => onChanged(AuthMode.signIn),
              ),
            ),
            const SizedBox(width: 3),
            Expanded(
              child: _RectSegmentTab(
                key: const Key('auth_tab_sign_up'),
                label: 'Sign Up',
                active: isSignUp,
                palette: palette,
                onTap: () => onChanged(AuthMode.signUp),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RectSegmentTab extends StatelessWidget {
  const _RectSegmentTab({
    super.key,
    required this.label,
    required this.active,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final bool active;
  final AuthSurfacePalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 160),
          style: (context.text.labelLarge ?? const TextStyle()).copyWith(
            fontSize: 12.5,
            color: active ? palette.inkPrimary : palette.inkSecondary,
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            letterSpacing: -0.1,
          ),
          child: Text(label),
        ),
      ),
    );
  }
}

/// Compact rectangular social OAuth button (`36px` tall, `8px` corner radius).
class _SocialRectButton extends StatelessWidget {
  const _SocialRectButton({
    super.key,
    required this.provider,
    required this.label,
    required this.palette,
    required this.isLoading,
    required this.disabled,
    required this.onTap,
  });

  final AuthProviderType provider;
  final String label;
  final AuthSurfacePalette palette;
  final bool isLoading;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(11);

    return Semantics(
      button: true,
      label: 'Continue with ${provider.displayName}',
      child: Tooltip(
        message: 'Continue with ${provider.displayName}',
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: disabled && !isLoading ? 0.5 : 1.0,
          child: SizedBox(
            height: 42,
            child: Material(
              color: palette.socialBg,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(color: palette.socialBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: radius,
                onTap: disabled ? null : onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Center(
                    child: isLoading
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: palette.socialFg,
                            ),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SocialProviderGlyph(
                                provider: provider,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.labelMedium?.copyWith(
                                    color: palette.socialFg,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dense enterprise rectangular text field (`8px` corner radius) with subtle
/// outer `2.5px` focus halo ring and optional inline header trailing action.
class _CompactRectTextField extends StatefulWidget {
  const _CompactRectTextField({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.hint,
    required this.palette,
    this.labelTrailing,
    this.icon,
    this.keyboardType,
    this.obscureText = false,
    this.suffix,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final Widget? labelTrailing;
  final String hint;
  final IconData? icon;
  final AuthSurfacePalette palette;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Widget? suffix;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;

  @override
  State<_CompactRectTextField> createState() => _CompactRectTextFieldState();
}

class _CompactRectTextFieldState extends State<_CompactRectTextField> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final iconColor = _focused ? palette.focusRing : palette.inkSecondary;

    final inputRadius = BorderRadius.circular(11);
    final enabledOutline = OutlineInputBorder(
      borderRadius: inputRadius,
      borderSide: BorderSide(color: palette.border),
    );
    final focusedOutline = OutlineInputBorder(
      borderRadius: inputRadius,
      borderSide: BorderSide(color: palette.focusRing, width: 1.3),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium?.copyWith(
                    color: palette.inkSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              if (widget.labelTrailing != null) widget.labelTrailing!,
            ],
          ),
        ),
        Focus(
          onFocusChange: (hasFocus) {
            if (_focused != hasFocus && mounted) {
              setState(() => _focused = hasFocus);
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: _focused
                  ? [
                      BoxShadow(
                        color: palette.focusRing.withAlpha(
                          palette.isMinimal
                              ? (palette.isDark ? 36 : 24)
                              : (palette.isDark ? 42 : 24),
                        ),
                        spreadRadius: 2.2,
                        blurRadius: 0,
                      ),
                    ]
                  : const [],
            ),
            child: TextField(
              key: widget.fieldKey,
              controller: widget.controller,
              keyboardType: widget.keyboardType,
              obscureText: widget.obscureText,
              textInputAction: widget.textInputAction,
              autofillHints: widget.autofillHints,
              onSubmitted: widget.onSubmitted,
              style: context.text.bodyMedium?.copyWith(
                color: palette.inkPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              cursorColor: palette.focusRing,
              decoration: InputDecoration(
                isDense: true,
                hintText: widget.hint,
                hintStyle: context.text.bodyMedium?.copyWith(
                  color: palette.inkTertiary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                ),
                filled: true,
                fillColor: palette.inputFill,
                prefixIcon: widget.icon != null
                    ? Icon(widget.icon, size: 17, color: iconColor)
                    : null,
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                suffixIcon: widget.suffix,
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 38,
                  minHeight: 38,
                ),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: widget.icon != null ? 10 : 13,
                  vertical: 12,
                ),
                border: enabledOutline,
                enabledBorder: enabledOutline,
                disabledBorder: enabledOutline,
                focusedBorder: focusedOutline,
                errorBorder: enabledOutline,
                focusedErrorBorder: focusedOutline,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PasswordEyeButton extends StatelessWidget {
  const _PasswordEyeButton({
    super.key,
    required this.obscured,
    required this.color,
    required this.onTap,
  });

  final bool obscured;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(6);
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Semantics(
        button: true,
        label: obscured ? 'Show password' : 'Hide password',
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: SizedBox(
              width: 28,
              height: 28,
              child: Center(
                child: Icon(
                  obscured
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 16,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineActionLink extends StatelessWidget {
  const _InlineActionLink({
    super.key,
    required this.label,
    required this.palette,
    required this.disabled,
    required this.onTap,
  });

  final String label;
  final AuthSurfacePalette palette;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = palette.accent;
    final radius = BorderRadius.circular(4);

    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: disabled ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          child: Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: disabled ? accent.withAlpha(110) : accent,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordStrengthRow extends StatelessWidget {
  const _PasswordStrengthRow({
    required this.strength,
    required this.palette,
  });

  final PasswordStrength strength;
  final AuthSurfacePalette palette;

  @override
  Widget build(BuildContext context) {
    final Color activeColor;
    if (palette.isMinimal) {
      activeColor = switch (strength.score) {
        1 => palette.errorAccent,
        2 => palette.inkSecondary,
        3 => palette.accentSecondary,
        _ => palette.isDark ? palette.accent : palette.infoAccent,
      };
    } else if (!palette.isDark) {
      activeColor = switch (strength.score) {
        1 => const Color(0xFFB84A62),
        2 => const Color(0xFFB57A28),
        3 => const Color(0xFF6B8A56),
        _ => const Color(0xFF4F8A68),
      };
    } else {
      activeColor = switch (strength.score) {
        1 => const Color(0xFFEF7E9C),
        2 => const Color(0xFFF3B778),
        3 => const Color(0xFFEBD77D),
        _ => const Color(0xFF7DE2C8),
      };
    }

    return Row(
      children: [
        Expanded(
          child: Row(
            children: List.generate(4, (index) {
              final filled = index < strength.score;
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 3.5,
                  margin: EdgeInsets.only(right: index < 3 ? 4 : 0),
                  decoration: BoxDecoration(
                    color: filled
                        ? activeColor
                        : (palette.isDark
                            ? Colors.white.withAlpha(24)
                            : Colors.black.withAlpha(18)),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          strength.label.toUpperCase(),
          style: SkiftTheme.mono(
            color: activeColor,
            size: 9,
            weight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

/// Authoritative rectangular primary CTA button (`40px` tall, `8px` corner
/// radius, subtle top specular sheen, zero pill geometry).
class _PrimaryRectButton extends StatefulWidget {
  const _PrimaryRectButton({
    super.key,
    required this.label,
    this.loadingLabel = 'Please wait...',
    required this.isLoading,
    required this.disabled,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final String loadingLabel;
  final bool isLoading;
  final bool disabled;
  final AuthSurfacePalette palette;
  final VoidCallback onTap;

  @override
  State<_PrimaryRectButton> createState() => _PrimaryRectButtonState();
}

class _PrimaryRectButtonState extends State<_PrimaryRectButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final radius = BorderRadius.circular(12);
    final fg = palette.primaryCtaFg;
    final gradientColors = _hovered
        ? [palette.primaryCtaHoverTop, palette.primaryCtaHoverBottom]
        : [palette.primaryCtaTop, palette.primaryCtaBottom];

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: widget.disabled && !widget.isLoading ? 0.52 : 1.0,
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: gradientColors,
            ),
            border: Border.all(color: palette.primaryCtaBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: palette.primaryCtaShadow.withAlpha(
                  palette.isMinimal
                      ? (palette.isDark ? 24 : 26)
                      : (palette.isDark ? 34 : 26),
                ),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              borderRadius: radius,
              onTap: widget.disabled ? null : widget.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.isLoading) ...[
                      SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: fg,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      widget.isLoading ? widget.loadingLabel : widget.label,
                      style: context.text.titleSmall?.copyWith(
                        color: fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.15,
                      ),
                    ),
                    if (!widget.isLoading) ...[
                      const SizedBox(width: 6),
                      AnimatedSlide(
                        duration: const Duration(milliseconds: 150),
                        offset: _hovered ? const Offset(0.12, 0) : Offset.zero,
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: fg,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact rectangular status alert banner (`8px` radius) with sharp left
/// accent bar.
class _AuthStatusBanner extends StatelessWidget {
  const _AuthStatusBanner({
    super.key,
    required this.message,
    required this.isError,
    required this.palette,
  });

  final String message;
  final bool isError;
  final AuthSurfacePalette palette;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? palette.errorAccent : palette.infoAccent;
    final bg = isError ? palette.errorBg : palette.infoBg;
    final fg = isError ? palette.errorFg : palette.infoFg;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: accent.withAlpha(90)),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        isError
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 15,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        message,
                        style: context.text.bodySmall?.copyWith(
                          color: fg,
                          fontSize: 12,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact centered rectangular dialog for resetting a local account password.
class _ForgotPasswordDialog extends ConsumerStatefulWidget {
  const _ForgotPasswordDialog({required this.initialEmail});

  final String initialEmail;

  @override
  ConsumerState<_ForgotPasswordDialog> createState() =>
      _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends ConsumerState<_ForgotPasswordDialog> {
  late final TextEditingController _emailCtrl;
  final _newPassCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isCloud = ref.read(authProvider.notifier).isCloudEnabled;
    final emailErr = AuthCrypto.validateEmail(_emailCtrl.text);
    if (emailErr != null) {
      setState(() => _error = emailErr);
      return;
    }
    if (!isCloud) {
      final passErr = AuthCrypto.validatePassword(_newPassCtrl.text);
      if (passErr != null) {
        setState(() => _error = passErr);
        return;
      }
    }
    setState(() => _error = null);
    final ok = isCloud
        ? await ref.read(authProvider.notifier).sendPasswordResetEmail(
              email: _emailCtrl.text.trim(),
            )
        : await ref.read(authProvider.notifier).resetPassword(
              email: _emailCtrl.text.trim(),
              newPassword: _newPassCtrl.text,
            );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = ref.read(authProvider).errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final minimalSetting = ref.watch(
      appSettingsProvider.select((s) => s.minimalColorScheme),
    );
    final palette = AuthSurfacePalette.resolve(
      context,
      minimalOverride: minimalSetting,
    );
    final isLoading = ref.watch(authProvider).isLoading;
    final isCloud = ref.read(authProvider.notifier).isCloudEnabled;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 364),
              child: Material(
                color: palette.panelSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: palette.border),
                ),
                elevation: 18,
                shadowColor:
                    Colors.black.withAlpha(palette.isDark ? 140 : 42),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Reset password',
                              style: SkiftTheme.display(
                                color: palette.inkPrimary,
                                size: 17,
                                weight: FontWeight.w700,
                                height: 1.2,
                                letterSpacing: -0.35,
                                fontFamily: context.tokens.fontFamily,
                              ),
                            ),
                          ),
                          _RectIconButton(
                            icon: Icons.close_rounded,
                            tooltip: 'Close password reset',
                            palette: palette,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isCloud
                            ? 'Enter your account email and we will send a password reset link from Skift.'
                            : 'Set a new password for an existing on-device Skift account.',
                        style: context.text.bodySmall?.copyWith(
                          color: palette.inkSecondary,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        _AuthStatusBanner(
                          message: _error!,
                          isError: true,
                          palette: palette,
                        ),
                      ],
                      const SizedBox(height: 12),
                      _CompactRectTextField(
                        fieldKey: const Key('reset_email_field'),
                        controller: _emailCtrl,
                        label: 'Account email',
                        hint: 'your@skift.app',
                        icon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                        palette: palette,
                        textInputAction: isCloud
                            ? TextInputAction.done
                            : TextInputAction.next,
                        onSubmitted: isCloud ? (_) => _submit() : null,
                      ),
                      if (!isCloud) ...[
                        const SizedBox(height: 9),
                        _CompactRectTextField(
                          fieldKey: const Key('reset_password_field'),
                          controller: _newPassCtrl,
                          label: 'New password',
                          hint: 'Min. 8 characters',
                          icon: Icons.lock_reset_rounded,
                          obscureText: true,
                          palette: palette,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                        ),
                      ],
                      const SizedBox(height: 14),
                      _PrimaryRectButton(
                        key: const Key('reset_submit_button'),
                        label: isCloud ? 'Send reset link' : 'Update password',
                        loadingLabel: isCloud ? 'Sending...' : 'Updating...',
                        isLoading: isLoading,
                        disabled: isLoading,
                        palette: palette,
                        onTap: _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectFacebookDialog extends ConsumerStatefulWidget {
  const _ConnectFacebookDialog({required this.pendingLink});

  final PendingFacebookLink pendingLink;

  @override
  ConsumerState<_ConnectFacebookDialog> createState() =>
      _ConnectFacebookDialogState();
}

class _ConnectFacebookDialogState
    extends ConsumerState<_ConnectFacebookDialog> {
  late final TextEditingController _emailCtrl;
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  bool _creatingNew = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.pendingLink.email);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = widget.pendingLink.emailMissing
        ? _emailCtrl.text.trim().toLowerCase()
        : widget.pendingLink.email;
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter your Skift email address.');
      return;
    }
    final password = _passwordCtrl.text;
    if (password.isEmpty) {
      setState(() => _error = 'Enter your Skift password to continue.');
      return;
    }
    setState(() {
      _submitting = true;
      _creatingNew = false;
      _error = null;
    });
    final err = await ref
        .read(authProvider.notifier)
        .confirmFacebookAccountLink(
          pendingLink: widget.pendingLink,
          email: email,
          password: password,
        );
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitting = false;
        _error = err;
      });
    }
  }

  Future<void> _createNewAccount() async {
    setState(() {
      _submitting = true;
      _creatingNew = true;
      _error = null;
    });
    final err = await ref
        .read(authProvider.notifier)
        .confirmFacebookAccountLink(
          pendingLink: widget.pendingLink,
          createNewAccount: true,
        );
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitting = false;
        _creatingNew = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final minimalSetting = ref.watch(
      appSettingsProvider.select((s) => s.minimalColorScheme),
    );
    final palette = AuthSurfacePalette.resolve(
      context,
      minimalOverride: minimalSetting,
    );
    final needsEmail = widget.pendingLink.emailMissing;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 364),
              child: Material(
                color: palette.panelSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: palette.border),
                ),
                elevation: 18,
                shadowColor:
                    Colors.black.withAlpha(palette.isDark ? 140 : 42),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Connect Facebook account',
                              style: SkiftTheme.display(
                                color: palette.inkPrimary,
                                size: 17,
                                weight: FontWeight.w700,
                                height: 1.2,
                                letterSpacing: -0.35,
                                fontFamily: context.tokens.fontFamily,
                              ),
                            ),
                          ),
                          _RectIconButton(
                            icon: Icons.close_rounded,
                            tooltip: 'Cancel Facebook connection',
                            palette: palette,
                            onTap: _submitting
                                ? () {}
                                : () => Navigator.of(context).pop(false),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        needsEmail
                            ? 'Facebook did not share an email for ${widget.pendingLink.displayName}. Enter your existing Skift email and password to connect Facebook, or create a new account.'
                            : 'An account with ${widget.pendingLink.email} already exists. Confirm your Skift password to connect Facebook (${widget.pendingLink.displayName}) to this account.',
                        style: context.text.bodySmall?.copyWith(
                          color: palette.inkSecondary,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        _AuthStatusBanner(
                          message: _error!,
                          isError: true,
                          palette: palette,
                        ),
                      ],
                      if (needsEmail) ...[
                        const SizedBox(height: 12),
                        _CompactRectTextField(
                          fieldKey: const Key('fb_link_email_field'),
                          controller: _emailCtrl,
                          label: 'Skift email',
                          hint: 'your@skift.app',
                          icon: Icons.mail_outline_rounded,
                          keyboardType: TextInputType.emailAddress,
                          palette: palette,
                          textInputAction: TextInputAction.next,
                        ),
                      ],
                      const SizedBox(height: 10),
                      _CompactRectTextField(
                        fieldKey: const Key('fb_link_password_field'),
                        controller: _passwordCtrl,
                        label: 'Skift password',
                        hint: 'Enter your password',
                        icon: Icons.lock_outline_rounded,
                        obscureText: _obscurePassword,
                        palette: palette,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        suffix: GestureDetector(
                          onTap: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          child: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 16,
                            color: palette.inkSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _PrimaryRectButton(
                        key: const Key('fb_link_submit_button'),
                        label: 'Connect Facebook',
                        loadingLabel: 'Connecting...',
                        isLoading: _submitting && !_creatingNew,
                        disabled: _submitting,
                        palette: palette,
                        onTap: _submit,
                      ),
                      if (needsEmail) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton(
                            key: const Key('fb_link_create_new_button'),
                            onPressed: _submitting ? null : _createNewAccount,
                            child: Text(
                              _creatingNew
                                  ? 'Creating account...'
                                  : 'Create new Skift account instead',
                              style: context.text.labelMedium?.copyWith(
                                color: palette.inkSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
