import '../../shared/widgets/classic_heading.dart';
import '../../shared/widgets/classic_backdrop.dart';
import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/automix.dart';
import '../boombox/boombox_mode.dart';
import '../../core/audio/crossfade_replaygain.dart';
import '../../core/audio/spatial_stream_policy.dart';
import '../../core/auth/auth_models.dart';
import '../../core/config/skift_licenses.dart';
import '../../core/integrations/discord_rpc_service.dart';
import '../../core/models/audio_fx_state.dart';
import '../../core/models/home_feed.dart';
import '../../core/models/media_track.dart';
import '../../core/models/navigation_bar_style.dart';
import '../../core/models/player_appearance.dart';
import '../../core/models/ytm_region_filter.dart';
import '../../core/providers/audio_provider_extensions_controller.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/stats/listening_stats_service.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/appearance_controls.dart';
import '../../shared/widgets/apple_x_settings.dart';
import '../../shared/widgets/audio_settings_controls.dart';
import '../../shared/widgets/classic_settings_icons.dart';
import '../../shared/widgets/country_flag_icon.dart';
import '../../shared/widgets/inline_svg_icons.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/skift_luxury_switch.dart';
import '../../shared/widgets/minx_m3e_kit.dart';
import '../../shared/widgets/tactile_card.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../../shared/widgets/tyfs_widgets.dart';
import '../auth/auth_screen.dart';
import '../auth/widgets/auth_brand_artwork.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import '../explore/widgets/hi_res_library_tools_sheet.dart';
import '../integrations/integrations_settings_sheets.dart';
import '../player/now_playing_sheet.dart';
import '../player/widgets/audio_provider_extensions_sheet.dart';
import '../player/widgets/fx_console_sheet.dart';
import '../player/widgets/player_appearance_selector.dart';
import '../player/widgets/quality_picker_sheet.dart';
import '../shell/widgets/app_ui_style_selector.dart';
import '../shell/widgets/navigation_bar_style_selector.dart';
import '../stats/listening_stats_sheet.dart';
import 'widgets/appearance_selectors.dart';
import 'widgets/minx_settings_view.dart';
import '../../shared/widgets/expressive_settings_controls.dart';
import 'widgets/settings_shortcuts.dart';
import 'widgets/classic_settings_cards.dart';
import 'widgets/settings_search_bar.dart';
import 'account_settings_page.dart';
import 'profile_avatar_picker_sheet.dart';
import 'music_tweaks_page.dart';
import 'bug_report_sheet.dart';
import 'buy_me_a_coffee_page.dart';
import 'qr_device_login_sheet.dart';

export 'widgets/appearance_selectors.dart';

part 'audio_settings_pages.dart';

Color _settingsCanvasBg(BuildContext context) =>
    context.tokens.isMaterial3Expressive
        ? MinxPalette.canvas(context)
        : context.tokens.isAppleX
        ? AppleXSettings.canvas(context)
        : Theme.of(context).brightness == Brightness.dark
            ? context.tokens.canvas
            : SoundLabMinimalPalette.canvas(context);

Color _settingsCardBg(BuildContext context) =>
    context.tokens.isAppleX
        ? AppleXSettings.surface(context)
        : Theme.of(context).brightness == Brightness.dark
            ? context.tokens.surface
            : SoundLabMinimalPalette.lightCard;

Color _settingsBorderColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? context.tokens.border
        : SoundLabMinimalPalette.lightHairline;

/// Full-screen Profile (`LB`) Account & Menu with custom Jiggicons-inspired
/// duotone animated SVG icons, tactile tap sounds (`Sounds` toggle), and
/// `Reduce Motions` accessibility control.
class ProfileMenuSheet extends ConsumerWidget {
  const ProfileMenuSheet({
    super.key,
    this.onOpenLiked,
  });

  final VoidCallback? onOpenLiked;

  static bool _isReduceMotion(BuildContext context) {
    try {
      return ProviderScope.containerOf(context, listen: false)
          .read(appSettingsProvider)
          .reduceMotion;
    } catch (_) {
      return false;
    }
  }

  static void _safePop(BuildContext context) {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    }
  }

  static void _popToRoot(BuildContext context) {
    Navigator.of(context, rootNavigator: true)
        .popUntil((route) => route.isFirst);
  }

  static Future<void> _pushFullScreen(BuildContext context, Widget page) {
    final reduceMotion =
        _isReduceMotion(context) || MediaQuery.disableAnimationsOf(context);
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 260),
        reverseTransitionDuration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
        pageBuilder: (_, __, ___) => page,
        transitionsBuilder: (routeContext, anim, __, child) {
          if (reduceMotion) return child;
          final curved = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          final slidingChild = SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.035),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
          return FadeTransition(
            opacity: curved,
            child: slidingChild,
          );
        },
      ),
    );
  }

  static void _openEffectsConsole(
    BuildContext context,
    WidgetRef ref, {
    String fallbackTitle = 'Audio Effects Console',
  }) {
    final track = ref.read(audioControllerProvider).currentTrack;
    final canOpenFullPlayerFx =
        track != null && !track.isLive && track.provider != TrackProvider.radio;
    if (canOpenFullPlayerFx) {
      final rootNav = Navigator.of(context, rootNavigator: true);
      rootNav.popUntil((route) => route.isFirst);
      NowPlayingSheet.show(
        rootNav.context,
        initialTab: NowPlayingTab.fx,
      );
      return;
    }
    _pushFullScreen(
      context,
      _SoundEffectsConsolePage(title: fallbackTitle),
    );
  }

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onOpenLiked,
  }) {
    return _pushFullScreen(
      context,
      ProfileMenuSheet(onOpenLiked: onOpenLiked),
    );
  }

  static Future<void> showAppearanceSheet(BuildContext context) {
    return _pushFullScreen(context, const _AppearancePage());
  }

  static Future<void> showAppSettingsSheet(
    BuildContext context, {
    bool focusSearch = false,
  }) {
    return _pushFullScreen(context, _AppSettingsPage(focusSearch: focusSearch));
  }

  static Future<void> showBuyMeACoffeeSheet(BuildContext context) {
    return _pushFullScreen(context, const BuyMeACoffeePage());
  }

  static Future<void> showAccountSettingsSheet(
    BuildContext context, {
    AccountSettingsSection initialSection = AccountSettingsSection.overview,
  }) {
    return AccountSettingsPage.show(context, initialSection: initialSection);
  }

  String _themeLabel(
    ThemeMode mode, {
    required bool isMinimal,
    AppColorScheme colorScheme = AppColorScheme.sunsetPeach,
  }) {
    final base = switch (mode) {
      ThemeMode.dark => 'Obsidian',
      ThemeMode.light => 'Paper',
      ThemeMode.system => 'System',
    };
    if (isMinimal) return '$base · Minimal';
    if (colorScheme == AppColorScheme.emeraldGreen) return '$base · Emerald';
    if (colorScheme == AppColorScheme.orchidLilac) return '$base · Purple';
    return base;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final themeMode = ref.watch(themeModeProvider);
    final sleepTimer = ref.watch(sleepTimerProvider);
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    final authState = ref.watch(authProvider);
    final spotifySync = ref.watch(spotifySyncProvider);
    final weeklyStats = ref
        .watch(listeningStatsProvider)
        .currentSummary(ListeningStatsRange.week7d);

    if (settings.uiStyle.isMinxM3e) {
      return MinxSettingsView(
        onOpenAuth: (mode) => _openAuthPage(context, initialMode: mode),
        onOpenAppearance: () => showAppearanceSheet(context),
        onOpenAppSettings: () => showAppSettingsSheet(context),
        onSearch: () => showAppSettingsSheet(context, focusSearch: true),
        onOpenRegionFilter: () => _showYtmRegionFilterPage(context),
        onOpenSleepTimer: () => _showSleepTimerPage(context),
        onOpenAbout: () => _showAboutPage(context),
        onOpenEffectsConsole: () => _openEffectsConsole(context, ref),
        onOpenLiked: () {
          _popToRoot(context);
          if (onOpenLiked != null) {
            onOpenLiked!();
          } else {
            ref.read(libraryTabProvider.notifier).state = LibraryTab.liked;
            ref.read(activeTabProvider.notifier).state = 1;
          }
        },
        onOpenCrate: () {
          _popToRoot(context);
          ref.read(libraryTabProvider.notifier).state = LibraryTab.device;
          final prev = ref.read(libraryOpenRequestProvider);
          ref.read(libraryOpenRequestProvider.notifier).state = (
            seq: (prev?.seq ?? 0) + 1,
            tab: LibraryTab.device,
          );
          ref.read(activeTabProvider.notifier).state = 1;
        },
        onOpenBuyMeACoffee: () => showBuyMeACoffeeSheet(context),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerInk = SoundLabMinimalPalette.primaryText(context);
    final headerHairline = SoundLabMinimalPalette.hairline(context);

    final preferences = <Widget>[
      const _SectionLabel('PREFERENCES'),
      const SizedBox(height: 8),
      _MenuGroupCard(
        children: [
          _ProfileMenuRow(
            key: const Key('profile_appearance_item'),
            svgAsset: 'assets/icons/jigg_appearance.svg',
            motion: JiggMotion.pendulumRock,
            iconAccent: SkiftPalette.electricViolet,
            title: 'Appearance',
            trailingBadge: _themeLabel(
              themeMode,
              isMinimal: settings.minimalColorScheme,
              colorScheme: settings.colorScheme,
            ),
            onTap: () => showAppearanceSheet(context),
          ),
          _ProfileMenuRow(
            key: const Key('profile_app_settings_item'),
            svgAsset: 'assets/icons/jigg_settings.svg',
            motion: JiggMotion.spinSpring,
            iconAccent: SkiftPalette.neonMagenta,
            title: 'App Settings',
            onTap: () => showAppSettingsSheet(context),
          ),
          _ProfileMenuRow(
            key: const Key('profile_ytm_region_filter_item'),
            svgAsset: 'assets/icons/jigg_region_filter.svg',
            motion: JiggMotion.pendulumRock,
            iconAccent: SkiftPalette.coralRed,
            title: 'Hide YT Music Regions',
            trailingBadge: settings.hiddenYtFilterCount > 0
                ? '${settings.hiddenYtFilterCount} HIDDEN'
                : 'OFF',
            onTap: () => _showYtmRegionFilterPage(context),
          ),
        ],
      ),
      const SizedBox(height: 16),
    ];

    return Scaffold(
      key: const Key('profile_menu_sheet'),
      backgroundColor: context.tokens.isAppleX
          ? AppleXSettings.canvas(context)
          : SoundLabMinimalPalette.canvas(context),
      body: SizedBox.expand(
        child: SafeArea(
          child: Column(
            children: [
              if (tokens.isAppleX)
                _FullScreenMenuHeader(
                  title: 'Settings',
                  closeLabel: 'Close settings',
                  onClose: () {
                    JiggFeedback.playTap(ref);
                    _safePop(context);
                  },
                )
              else
                Padding(
                  key: const Key('classic_settings_header'),
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: tokens.isClassic ? const ClassicHeading('Settings', size: 45)
                            : Text(
                          'Settings',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.headlineLarge?.copyWith(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.9,
                            height: 1.06,
                            color: headerInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Semantics(
                        button: true,
                        label: 'Close settings',
                        child: GestureDetector(
                          key: const Key('classic_settings_close_btn'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            JiggFeedback.playTap(ref);
                            _safePop(context);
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
                                    : headerHairline,
                                width: 0.8,
                              ),
                            ),
                            child: Center(
                              child: Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: headerInk,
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
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
                  physics: SkiftScrollPhysics.vertical,
                  children: [
                    SettingsSearchBar.shortcut(
                      key: const Key('profile_search_settings'),
                      onTap: () {
                        JiggFeedback.playTap(ref);
                        showAppSettingsSheet(context, focusSearch: true);
                      },
                    ),
                    const SizedBox(height: 16),
                    // 1. Live Account Hero Card (Guest Sign-In / Signed-In Profile)
                    SettingsEntrance(
                      order: 1,
                      child: _AccountSignInCard(
                        user: authState.user,
                        effectiveAvatarUrl:
                            settings.effectiveAvatarUrlFor(authState.user),
                        isBusy: authState.isLoading,
                        onTapAvatar: () {
                          JiggFeedback.playTap(ref);
                          ProfileAvatarPickerSheet.show(
                            context,
                            initialAvatarUrl:
                                settings.effectiveAvatarUrlFor(authState.user),
                          );
                        },
                        spotifySyncedPlaylists: spotifySync.playlists.length,
                        spotifySyncing: spotifySync.isSyncing,
                        onTapSyncSpotify:
                            authState.user?.provider == AuthProviderType.spotify
                                ? () {
                                    JiggFeedback.playTap(ref);
                                    ref
                                        .read(spotifySyncProvider.notifier)
                                        .syncAllPlaylists();
                                  }
                                : null,
                        onTapSignIn: () {
                          JiggFeedback.playTap(ref);
                          _openAuthPage(context, initialMode: AuthMode.signIn);
                        },
                        onTapSignUp: () {
                          JiggFeedback.playTap(ref);
                          _openAuthPage(context, initialMode: AuthMode.signUp);
                        },
                        onTapAccountSettings: authState.user == null
                            ? null
                            : () {
                                JiggFeedback.playTap(ref);
                                AccountSettingsPage.show(context);
                              },
                        onTapQrLogin: authState.user == null
                            ? null
                            : () {
                                JiggFeedback.playTap(ref);
                                QrDeviceLoginSheet.show(context);
                              },
                        onTapCloudSync: authState.user == null
                            ? null
                            : () async {
                                JiggFeedback.playTap(ref);
                                final res = await ref
                                    .read(authProvider.notifier)
                                    .syncCloudNow();
                                if (!context.mounted) return;
                                final message = res.synced
                                    ? 'Cloud library & presets synced.'
                                    : (res.direction == 'skipped'
                                        ? 'Cloud sync requires a Skift Cloud account.'
                                        : (res.errorMessage ??
                                            'Could not reach Skift Cloud right now.'));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(message),
                                    behavior: SnackBarBehavior.floating,
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                        onTapSecurity: authState.user == null
                            ? null
                            : () {
                                JiggFeedback.playTap(ref);
                                AccountSettingsPage.show(
                                  context,
                                  initialSection: AccountSettingsSection.security,
                                );
                              },
                      ),
                    ),
                    const SizedBox(height: 14),

                    SettingsShortcuts(
                      onOpenEffects: () => _openEffectsConsole(context, ref),
                      onOpenCrate: () {
                        _popToRoot(context);
                        ref.read(libraryTabProvider.notifier).state =
                            LibraryTab.device;
                        final prev = ref.read(libraryOpenRequestProvider);
                        ref.read(libraryOpenRequestProvider.notifier).state = (
                          seq: (prev?.seq ?? 0) + 1,
                          tab: LibraryTab.device,
                        );
                        ref.read(activeTabProvider.notifier).state = 1;
                      },
                    ),
                    const SizedBox(height: 16),

                    if (tokens.isClassic) ...preferences,
                    const _SectionLabel('YOUR LISTENING'),
                    const SizedBox(height: 8),
                    _MenuGroupCard(
                      children: [
                        _ProfileMenuRow(
                          key: const Key('profile_listening_stats_item'),
                          svgAsset: 'assets/icons/jigg_quality.svg',
                          motion: JiggMotion.elasticPop,
                          iconAccent: tokens.accent,
                          title: 'Listening Stats',
                          trailingBadge: weeklyStats.hasData
                              ? (weeklyStats.currentStreakDays > 0
                                  ? '${ListeningStatsFormatter.formatDuration(weeklyStats.totalListenedSec)} · ${weeklyStats.currentStreakDays}D'
                                  : ListeningStatsFormatter.formatDuration(
                                      weeklyStats.totalListenedSec,
                                    ))
                              : null,
                          onTap: () => ListeningStatsPage.open(context),
                        ),
                        if (tokens.isAppleX)
                          AppleXSettingsRow(
                            key: const Key('open_boombox_mode'),
                            title: 'BoomBox Mode',
                            onTap: () => BoomBoxMode.open(context),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 2.5. Sound Source Main Section (YT Music vs SoundCloud)
                    const _SectionLabel('SOUND SOURCE'),
                    const SizedBox(height: 8),
                    if (tokens.isAppleX)
                      const SoundSourceSelector(
                        key: Key('profile_sound_source_section'),
                      )
                    else ...[
                      Container(
                        key: const Key('profile_sound_source_section'),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withAlpha(27)
                              : const Color(0x20767680),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const SoundSourceSelector(),
                      ),
                      const SizedBox(height: 16),

                      const BoomBoxEntry(),
                    ],
                    const SizedBox(height: 16),
                    if (!tokens.isClassic) ...preferences,

                    // 4. Interactive Sounds & Motion Toggles
                    const _SectionLabel('SOUNDS & MOTION'),
                    const SizedBox(height: 8),
                    _MenuGroupCard(
                      children: [
                        _ProfileToggleRow(
                          key: const Key('setting_sounds_toggle'),
                          svgAsset: 'assets/icons/jigg_sound.svg',
                          motion: JiggMotion.chimeWiggle,
                          iconAccent: SkiftPalette.wordmarkLilac,
                          title: 'Sounds',
                          subtitle: settings.soundsEnabled
                              ? 'Tap sounds on'
                              : 'Tap sounds muted',
                          value: settings.soundsEnabled,
                          isSoundsMasterToggle: true,
                          onChanged: settingsCtrl.setSoundsEnabled,
                        ),
                        _ProfileToggleRow(
                          key: const Key('setting_reduce_motion_toggle'),
                          svgAsset: 'assets/icons/jigg_motion.svg',
                          motion: JiggMotion.chimeWiggle,
                          iconAccent: SkiftPalette.iceCyan,
                          title: 'Reduce Motions',
                          subtitle: settings.reduceMotion
                              ? 'Icon animations off'
                              : 'Icon animations on',
                          value: settings.reduceMotion,
                          onChanged: settingsCtrl.setReduceMotion,
                        ),
                        _ProfileToggleRow(
                          key: const Key('setting_search_genre_showcase_toggle'),
                          svgAsset: kSettingsSearchGenreCardsIconAsset,
                          motion: JiggMotion.elasticPop,
                          iconAccent: tokens.accent,
                          title: 'Search Genre Cards',
                          subtitle: settings.searchGenreShowcaseEnabled
                              ? 'Shown in Search'
                              : 'Hidden from Search',
                          value: settings.searchGenreShowcaseEnabled,
                          onChanged: settingsCtrl.setSearchGenreShowcaseEnabled,
                        ),
                        _ProfileToggleRow(
                          key: const Key('setting_library_moods_genres_toggle'),
                          svgAsset: kSettingsLibraryMoodsIconAsset,
                          motion: JiggMotion.elasticPop,
                          iconAccent: SkiftPalette.wordmarkLilac,
                          title: 'Moods & Genres in Library',
                          subtitle: settings.libraryShowMoodsGenres
                              ? 'Cards shown in Library'
                              : 'Cards hidden in Library',
                          value: settings.libraryShowMoodsGenres,
                          onChanged: settingsCtrl.setLibraryShowMoodsGenres,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 5. Audio & Library Group (core playback controls + favorites)
                    const _SectionLabel('AUDIO & LIBRARY'),
                    const SizedBox(height: 8),
                    _MenuGroupCard(
                      children: [
                        _ProfileMenuRow(
                          key: const Key('profile_audio_quality_item'),
                          svgAsset: 'assets/icons/jigg_stream.svg',
                          motion: JiggMotion.elasticPop,
                          iconAccent: tokens.sunnyYellow,
                          title: 'Audio Quality & Providers',
                          onTap: () => QualityPickerSheet.show(context),
                        ),
                        _ProfileToggleRow(
                          key: const Key('setting_offline_mode_toggle'),
                          svgAsset: 'assets/icons/jigg_offline.svg',
                          motion: JiggMotion.liftTilt,
                          iconAccent: SkiftPalette.tangerine,
                          title: 'Offline Mode',
                          subtitle: settings.offlineMode
                              ? 'Online search is off'
                              : 'Play local music only',
                          value: settings.offlineMode,
                          onChanged: settingsCtrl.setOfflineMode,
                        ),
                        _ProfileToggleRow(
                          key: const Key('setting_video_mode_toggle'),
                          svgAsset: 'assets/icons/jigg_video.svg',
                          motion: JiggMotion.elasticPop,
                          iconAccent: SkiftPalette.neonMagenta,
                          title: 'Video Mode',
                          subtitle: settings.videoModeEnabled
                              ? 'Switch songs to video'
                              : 'Audio only',
                          value: settings.videoModeEnabled,
                          onChanged: settingsCtrl.setVideoModeEnabled,
                        ),
                        _ProfileMenuRow(
                          key: const Key('profile_sleep_timer_item'),
                          svgAsset: 'assets/icons/jigg_timer.svg',
                          motion: JiggMotion.pendulumRock,
                          iconAccent: SkiftPalette.electricViolet,
                          title: 'Sleep Timer',
                          trailingBadge: sleepTimer.isActive
                              ? sleepTimer.formattedRemaining
                              : null,
                          onTap: () => _showSleepTimerPage(context),
                        ),
                        _ProfileMenuRow(
                          key: const Key('profile_liked_music_item'),
                          svgAsset: 'assets/icons/jigg_heart.svg',
                          motion: JiggMotion.heartbeat,
                          iconAccent: SkiftPalette.coralRed,
                          title: 'Liked Music',
                          onTap: () {
                            _popToRoot(context);
                            if (onOpenLiked != null) {
                              onOpenLiked!();
                            } else {
                              ref.read(libraryTabProvider.notifier).state =
                                  LibraryTab.liked;
                              ref.read(activeTabProvider.notifier).state = 1;
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 5.5. Support Group (Buy me a coffee)
                    const _SectionLabel('SUPPORT'),
                    const SizedBox(height: 8),
                    _MenuGroupCard(
                      children: [
                        _ProfileMenuRow(
                          key: const Key('profile_buy_me_a_coffee_item'),
                          svgAsset: kBuyMeACoffeeIconAsset,
                          preserveIconColors: true,
                          iconSize: 28,
                          motion: JiggMotion.liftTilt,
                          iconAccent: const Color(0xFFFFDD00),
                          title: 'Buy me a coffee',
                          trailingBadge: 'SUPPORT',
                          onTap: () => showBuyMeACoffeeSheet(context),
                        ),
                        _ProfileMenuRow(
                          key: const Key('profile_report_bug_item'),
                          svgAsset: 'assets/icons/jigg_security_shield.svg',
                          motion: JiggMotion.liftTilt,
                          iconAccent: const Color(0xFFFF6B57),
                          title: 'Report a bug',
                          trailingBadge: 'DEBUG',
                          onTap: () => BugReportSheet.show(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 6. System & About Group
                    const _SectionLabel('SYSTEM & ABOUT'),
                    const SizedBox(height: 8),
                    _MenuGroupCard(
                      children: [
                        _ProfileMenuRow(
                          key: const Key('profile_about_item'),
                          svgAsset: 'assets/icons/jigg_about.svg',
                          motion: JiggMotion.chimeWiggle,
                          iconAccent: tokens.inkMuted,
                          title: 'About Skift',
                          onTap: () => _showAboutPage(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ).withClassicArt(context),
    );
  }

  static void _openAuthPage(
    BuildContext context, {
    AuthMode initialMode = AuthMode.signIn,
  }) {
    AuthScreen.show(context, initialMode: initialMode);
  }

  static void _showSleepTimerPage(BuildContext context) {
    _pushFullScreen(context, const _SleepTimerPage());
  }

  static void _showAboutPage(BuildContext context) {
    _pushFullScreen(context, const _AboutSkiftPage());
  }

  static void _showYtmRegionFilterPage(BuildContext context) {
    _pushFullScreen(context, const _YtmRegionFilterPage());
  }
}

class _FullScreenMenuHeader extends StatelessWidget {
  const _FullScreenMenuHeader({
    required this.title,
    required this.onClose,
    this.closeLabel = 'Back',
    this.trailing,
  });

  final String title;
  final VoidCallback onClose;
  final String closeLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      return AppleXSettingsHeader(
        title: title,
        onClose: onClose,
        closeLabel: closeLabel,
        trailing: trailing,
      );
    }
    final isMR = context.tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(isMR ? 16 : 18, isMR ? 12 : 10, isMR ? 16 : 18, 12),
      child: Row(
        children: [
          if (isMR)
            MinxGlassIconButton(
              icon: Icons.chevron_left_rounded,
              tooltip: closeLabel,
              size: 40,
              iconSize: 24,
              onTap: onClose,
            )
          else
            Semantics(
              button: true,
              label: closeLabel,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? Colors.white.withAlpha(12)
                        : SoundLabMinimalPalette.lightCard,
                    border: Border.all(
                      color: isDark ? Colors.white.withAlpha(28) : hairline,
                      width: 0.8,
                    ),
                  ),
                  child: Center(
                    child: TyfsIcon(
                      TyfsIconGlyph.chevronLeft,
                      size: 18,
                      color: fg,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: context.tokens.isClassic ? ClassicHeading(title, size: 30)
                : Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleLarge?.copyWith(
                color: fg,
                fontSize: isMR ? 22 : null,
                fontWeight: FontWeight.w800,
                letterSpacing: isMR ? -0.55 : -0.4,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _AccountSignInCard extends StatefulWidget {
  const _AccountSignInCard({
    required this.user,
    required this.onTapSignIn,
    required this.onTapSignUp,
    this.effectiveAvatarUrl,
    this.onTapAvatar,
    this.isBusy = false,
    this.spotifySyncedPlaylists = 0,
    this.spotifySyncing = false,
    this.onTapSyncSpotify,
    this.onTapAccountSettings,
    this.onTapQrLogin,
    this.onTapCloudSync,
    this.onTapSecurity,
  });

  final SkiftUser? user;
  final String? effectiveAvatarUrl;
  final VoidCallback? onTapAvatar;
  final bool isBusy;
  final int spotifySyncedPlaylists;
  final bool spotifySyncing;
  final VoidCallback? onTapSyncSpotify;
  final VoidCallback onTapSignIn;
  final VoidCallback onTapSignUp;
  final VoidCallback? onTapAccountSettings;
  final VoidCallback? onTapQrLogin;
  final Future<void> Function()? onTapCloudSync;
  final VoidCallback? onTapSecurity;

  @override
  State<_AccountSignInCard> createState() => _AccountSignInCardState();
}

class _AccountSignInCardState extends State<_AccountSignInCard> {
  bool _cloudSyncing = false;

  Future<void> _handleQuickCloudSync() async {
    final handler = widget.onTapCloudSync;
    if (_cloudSyncing || handler == null) return;
    setState(() => _cloudSyncing = true);
    try {
      await handler();
    } finally {
      if (mounted) setState(() => _cloudSyncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hairline = SoundLabMinimalPalette.hairline(context);
    final activeUser = widget.user;
    final isBusy = widget.isBusy;
    if (tokens.isAppleX) {
      return AppleXSettingsGroup(
        children: [
          AppleXSettingsRow(
            key: activeUser == null
                ? const Key('profile_sign_in_button')
                : const Key('profile_account_settings_button'),
            title: activeUser?.displayName ?? 'Sign in',
            subtitle: activeUser?.email ?? 'Sync playlists, AutoEQ and effects',
            leading: Stack(
              clipBehavior: Clip.none,
              children: [
                Semantics(
                  button: widget.onTapAvatar != null,
                  label: 'Customize profile icon',
                  child: TyfsAvatarBadge(
                    key: const Key('profile_avatar_edit_button'),
                    size: 42,
                    initials: activeUser?.initials,
                    imageUrl: widget.effectiveAvatarUrl,
                    onTap: widget.onTapAvatar,
                  ),
                ),
                if (widget.onTapAvatar != null)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: IgnorePointer(
                      child: Container(
                        key: const Key('apple_x_profile_avatar_pencil_badge'),
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppleXSettings.accent(context),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppleXSettings.surface(context),
                            width: 1.6,
                          ),
                        ),
                        child: Icon(
                          CupertinoIcons.pencil,
                          size: 10.5,
                          color: isDark
                              ? const Color(0xFF111114)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            onTap: isBusy
                ? null
                : activeUser == null
                    ? widget.onTapSignIn
                    : widget.onTapAccountSettings,
          ),
          if (activeUser == null)
            AppleXSettingsRow(
              key: const Key('profile_sign_up_button'),
              title: 'Create account',
              onTap: isBusy ? null : widget.onTapSignUp,
            )
          else ...[
            AppleXSettingsRow(
              key: const Key('profile_quick_qr_button'),
              title: 'QR login',
              onTap: isBusy ? null : widget.onTapQrLogin,
            ),
            AppleXSettingsRow(
              key: const Key('profile_quick_cloud_sync_button'),
              title: 'Sync with Skift Cloud',
              onTap: isBusy || _cloudSyncing ? null : _handleQuickCloudSync,
              trailing: _cloudSyncing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(CupertinoIcons.arrow_2_circlepath, size: 19),
            ),
            AppleXSettingsRow(
              key: const Key('profile_quick_security_button'),
              title: 'Security & password',
              onTap: isBusy ? null : widget.onTapSecurity,
            ),
            if (widget.onTapSyncSpotify != null)
              AppleXSettingsRow(
                key: const Key('profile_spotify_sync_button'),
                title: 'Sync Spotify',
                value: widget.spotifySyncing
                    ? 'Syncing…'
                    : '${widget.spotifySyncedPlaylists} playlists',
                onTap: widget.spotifySyncing ? null : widget.onTapSyncSpotify,
              ),
          ],
        ],
      );
    }

    return Container(
      padding: EdgeInsets.all(tokens.isClassic ? 20 : 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              tokens.isClassic ? tokens.classicControl.withAlpha(isDark ? 62 : 77) : tokens.accent.withAlpha(isDark ? 34 : 24),
              _settingsCardBg(context),
            ),
            _settingsCardBg(context),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: hairline,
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
                  Semantics(
                    button: widget.onTapAvatar != null,
                    label: 'Customize profile icon',
                    child: TyfsAvatarBadge(
                      key: const Key('profile_avatar_edit_button'),
                      size: tokens.isClassic ? 60 : 52,
                      initials: activeUser?.initials,
                      imageUrl: widget.effectiveAvatarUrl,
                      onTap: widget.onTapAvatar,
                    ),
                  ),
                  if (widget.onTapAvatar != null)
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
                              color: _settingsCardBg(context),
                              width: 1.8,
                            ),
                          ),
                          child: Icon(
                            Icons.edit_rounded,
                            size: 11,
                            color: tokens.onAccent,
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
                            activeUser?.displayName ?? 'Guest Listener',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleLarge?.copyWith(
                              fontSize: tokens.isClassic ? 24 : null,
                              letterSpacing: tokens.isClassic ? -.65 : null,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (activeUser != null) ...[
                          const SizedBox(width: 8),
                          if (activeUser.provider != AuthProviderType.email)
                            SocialProfileIcon(
                              key: const Key('profile_account_badge'),
                              provider: activeUser.provider,
                            )
                          else
                            Container(
                              key: const Key('profile_account_badge'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.accent.withAlpha(32),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: tokens.accent.withAlpha(110),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  buildInlineOrAssetSvg(
                                    kCloudStorageIconAsset,
                                    key: const Key('profile_account_cloud_icon'),
                                    size: 12,
                                    colorFilter: ColorFilter.mode(
                                      tokens.accent,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    activeUser.provider.badgeLabel,
                                    style: SkiftTheme.mono(
                                      color: tokens.accent,
                                      size: 8.5,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      activeUser?.email ??
                          'Sign in to sync playlists, AutoEQ & effects',
                      maxLines: activeUser == null ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.isClassic ? context.text.bodyMedium : context.text.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (activeUser == null)
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Sign in',
                    child: Material(
                      key: const Key('profile_sign_in_button'),
                      color: tokens.isClassic ? tokens.classicControl : MinxPalette.monoPillBg(context),
                      borderRadius: BorderRadius.circular(
                        tokens.isClassic || MinxPalette.isExpressive(context) ? 999 : 11,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(
                          tokens.isClassic || MinxPalette.isExpressive(context) ? 999 : 11,
                        ),
                        onTap: widget.onTapSignIn,
                        child: SizedBox(
                          height: tokens.isClassic ? 50 : 44,
                          child: Center(
                            child: Text(
                              'Sign in',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: tokens.isClassic ? 15 : 13,
                                fontWeight: FontWeight.w700,
                                color: tokens.isClassic ? tokens.onClassicControl : MinxPalette.monoPillFg(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Create account',
                    child: Material(
                      key: const Key('profile_sign_up_button'),
                      color: MinxPalette.elevatedFill(context),
                      borderRadius: BorderRadius.circular(
                        tokens.isClassic || MinxPalette.isExpressive(context) ? 999 : 11,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(
                          tokens.isClassic || MinxPalette.isExpressive(context) ? 999 : 11,
                        ),
                        onTap: widget.onTapSignUp,
                        child: SizedBox(
                          height: tokens.isClassic ? 50 : 44,
                          child: Center(
                            child: Text(
                              'Create account',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: tokens.isClassic ? 15 : 13,
                                fontWeight: FontWeight.w700,
                                color: MinxPalette.label(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Account Settings',
                    child: GestureDetector(
                      key: const Key('profile_account_settings_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: isBusy ? null : widget.onTapAccountSettings,
                      child: Opacity(
                        opacity: isBusy ? 0.6 : 1.0,
                        child: Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: SoundLabMinimalPalette.capsuleFill(context),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withAlpha(26)
                                  : hairline,
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              buildInlineOrAssetSvg(
                                kAccountSettingsIconAsset,
                                size: 17,
                                colorFilter: ColorFilter.mode(
                                  SoundLabMinimalPalette.primaryText(context),
                                  BlendMode.srcIn,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Account Settings',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.titleSmall?.copyWith(
                                    color: SoundLabMinimalPalette.primaryText(
                                      context,
                                    ),
                                    fontWeight: FontWeight.w700,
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
                const SizedBox(width: 8),
                _AccountQuickIconButton(
                  key: const Key('profile_quick_qr_button'),
                  tooltip: 'QR login · Sign in another device',
                  svgAsset: kQrCodeIconAsset,
                  accent: SkiftPalette.iceCyan,
                  onTap: isBusy ? null : widget.onTapQrLogin,
                ),
                const SizedBox(width: 8),
                _AccountQuickIconButton(
                  key: const Key('profile_quick_cloud_sync_button'),
                  tooltip: 'Sync with Skift Cloud',
                  svgAsset: kCloudSyncIconAsset,
                  accent: tokens.accent,
                  isLoading: _cloudSyncing,
                  onTap: isBusy || _cloudSyncing ? null : _handleQuickCloudSync,
                ),
                const SizedBox(width: 8),
                _AccountQuickIconButton(
                  key: const Key('profile_quick_security_button'),
                  tooltip: 'Security & password',
                  svgAsset: kSecurityShieldIconAsset,
                  accent: tokens.sunnyYellow,
                  onTap: isBusy ? null : widget.onTapSecurity,
                ),
              ],
            ),
          if (activeUser?.provider == AuthProviderType.spotify &&
              widget.onTapSyncSpotify != null) ...[
            const SizedBox(height: 10),
            GestureDetector(
              key: const Key('profile_spotify_sync_button'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.spotifySyncing ? null : widget.onTapSyncSpotify,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: tokens.surfaceHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _settingsBorderColor(context)),
                ),
                child: Row(
                  children: [
                    const SocialProviderGlyph(
                      provider: AuthProviderType.spotify,
                      size: 15,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.spotifySyncing
                            ? 'Syncing Spotify playlists...'
                            : (widget.spotifySyncedPlaylists > 0
                                ? '${widget.spotifySyncedPlaylists} Spotify ${widget.spotifySyncedPlaylists == 1 ? 'playlist' : 'playlists'} synced'
                                : 'Sync your Spotify playlists'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (widget.spotifySyncing)
                      SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tokens.accent,
                        ),
                      )
                    else
                      Icon(
                        Icons.sync_rounded,
                        size: 15,
                        color: tokens.inkMuted,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountQuickIconButton extends StatelessWidget {
  const _AccountQuickIconButton({
    super.key,
    required this.tooltip,
    required this.svgAsset,
    required this.accent,
    this.isLoading = false,
    this.onTap,
  });

  final String tooltip;
  final String svgAsset;
  final Color accent;
  final bool isLoading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null && !isLoading ? 0.55 : 1.0,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: SoundLabMinimalPalette.capsuleFill(context),
                shape: BoxShape.circle,
                border: Border.all(
                  color: SoundLabMinimalPalette.hairline(context),
                  width: 0.8,
                ),
              ),
              child: Center(
                child: isLoading
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: SoundLabMinimalPalette.primaryText(context),
                        ),
                      )
                    : buildInlineOrAssetSvg(
                        svgAsset,
                        size: 18.5,
                        colorFilter: ColorFilter.mode(
                          SoundLabMinimalPalette.primaryText(context),
                          BlendMode.srcIn,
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) return AppleXSettingsLabel(label);
    if (context.tokens.isMaterial3Expressive) {
      return ExpressiveSettingsLabel(label);
    }
    if (context.tokens.isClassic) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(5, 6, 4, 3),
        child: Text(label, style: context.text.labelLarge?.copyWith(
          fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 1.15,
          color: context.tokens.inkMuted,
        )),
      );
    }
    final isMR = context.tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 14),
      child: Text(
        label,
        style: isMR
            ? TextStyle(
                color: MinxPalette.secondaryLabel(context),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.65,
              )
            : TextStyle(
                color: isDark
                    ? Colors.white.withAlpha(158)
                    : Colors.black.withAlpha(158),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.55,
              ),
      ),
    );
  }
}

class _MenuGroupCard extends StatelessWidget {
  const _MenuGroupCard({
    required this.children,
    this.dividerIndent = 50,
    this.iconless = false,
  });

  final List<Widget> children;
  final double dividerIndent;
  final bool iconless;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      return AppleXSettingsGroup(
        indent: iconless ? 16 : 56,
        children: children,
      );
    }
    final tokens = context.tokens;
    if (tokens.isMaterial3Expressive) {
      return ExpressiveSettingsGroup(children: children);
    }
    if (tokens.isClassic) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (var i = 0; i < children.length; i++)
            SettingsEntrance(order: i + 1, child: children[i]),
        ],
      );
    }
    final isMR = tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const radius = 18.0;
    final dividerColor = isMR
        ? MinxPalette.separator(context)
        : (isDark
            ? Colors.white.withAlpha(32)
            : Colors.black.withAlpha(26));
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isMR
            ? MinxPalette.groupedSurface(context)
            : (isDark
                ? context.settingsCardColor
                : SoundLabMinimalPalette.lightCard),
        borderRadius: BorderRadius.circular(radius),
        border: isMR
            ? Border.all(color: MinxPalette.glassBorder(context), width: .65)
            : null,
        boxShadow: isDark || isMR
            ? null
            : const [
                BoxShadow(
                  color: Color(0x09000000),
                  offset: Offset(0, 2),
                  blurRadius: 8,
                ),
              ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: isMR ? 0.55 : 0.65,
                thickness: isMR ? 0.55 : 0.65,
                indent: iconless ? 16 : (isMR ? dividerIndent : 58),
                color: dividerColor,
              ),
          ],
        ],
      ),
    );
  }
}

/// Tinted tiles keep the Classic monoline artwork at full contrast.
class _SettingsIconTile extends StatelessWidget {
  const _SettingsIconTile({required this.child, this.tint});

  final Widget child;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: (tint ?? context.tokens.accent).withAlpha(dark ? 65 : 44),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }
}

class _ProfileMenuRow extends ConsumerStatefulWidget {
  const _ProfileMenuRow({
    required this.svgAsset,
    required this.motion,
    required this.iconAccent,
    required this.title,
    required this.onTap,
    super.key,
    this.trailingBadge,
    this.preserveIconColors = false,
    this.iconSize = 21,
  });

  final String svgAsset;
  final JiggMotion motion;
  final Color iconAccent;
  final String title;
  final VoidCallback onTap;
  final String? trailingBadge;
  final bool preserveIconColors;
  final double iconSize;

  @override
  ConsumerState<_ProfileMenuRow> createState() => _ProfileMenuRowState();
}

class _ProfileMenuRowState extends ConsumerState<_ProfileMenuRow> {
  final JiggIconController _iconCtrl = JiggIconController();

  @override
  void dispose() {
    _iconCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      return AppleXSettingsRow(
        title: widget.title,
        value: widget.trailingBadge,
        onTap: () {
          JiggFeedback.playTap(ref);
          widget.onTap();
        },
      );
    }
    final tokens = context.tokens;
    if (tokens.isClassic) {
      return ClassicSettingCard(
        artwork: widget.svgAsset,
        title: widget.title,
        badge: widget.trailingBadge,
        featured: widget.key == const Key('profile_listening_stats_item'),
        onTap: () {
          JiggFeedback.playTap(ref);
          widget.onTap();
        },
      );
    }
    final isMR = tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor = SoundLabMinimalPalette.primaryText(context);
    final classicTitleColor =
        isDark ? const Color(0xFFF2F2F7) : const Color(0xFF111114);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () {
          JiggFeedback.playTap(ref);
          _iconCtrl.jiggle();
          widget.onTap();
        },
        borderRadius: BorderRadius.circular(isMR ? 16 : 0),
        splashColor: effectiveColor.withAlpha(16),
        highlightColor: effectiveColor.withAlpha(8),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isMR ? 14 : 16,
            vertical: 11,
          ),
          child: Row(
            children: [
              isMR
                  ? Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: MinxPalette.elevatedFill(context),
                        borderRadius: BorderRadius.circular(8.5),
                      ),
                      child: Center(
                        child: JiggIcon(
                          svgAsset: widget.svgAsset,
                          color: effectiveColor,
                          size: widget.iconSize - 2,
                          motion: widget.motion,
                          controller: _iconCtrl,
                          preserveColors: widget.preserveIconColors,
                        ),
                      ),
                    )
                  : _SettingsIconTile(
                      tint: widget.iconAccent,
                      child: Center(
                        child: JiggIcon(
                          svgAsset: widget.svgAsset,
                          svgStringOverride: ClassicSettingsIcons.resolveSvg(
                            svgAsset: widget.svgAsset,
                            title: widget.title,
                          ),
                          color: ClassicSettingsIcons.iconColor(context),
                          size: 20,
                          motion: widget.motion,
                          controller: _iconCtrl,
                        ),
                      ),
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: isMR ? effectiveColor : classicTitleColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              if (widget.trailingBadge != null) ...[
                const SizedBox(width: 8),
                isMR
                    ? MinxFidelityBadge(label: widget.trailingBadge!)
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 123),
                        child: Text(
                          widget.trailingBadge!,
                          textAlign: TextAlign.end,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: ClassicSettingsIcons.valueTextColor(context),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
              ],
              const SizedBox(width: 8),
              isMR
                  ? TyfsIcon(
                      TyfsIconGlyph.chevronRight,
                      size: 15,
                      color: MinxPalette.tertiaryLabel(context),
                    )
                  : ClassicSettingsIcons.build(
                      ClassicSettingsIcons.chevronRight,
                      context: context,
                      size: 16,
                      color: ClassicSettingsIcons.chevronColor(context),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileToggleRow extends ConsumerStatefulWidget {
  const _ProfileToggleRow({
    required this.svgAsset,
    required this.motion,
    required this.iconAccent,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.isSoundsMasterToggle = false,
    this.leading,
    super.key,
  });

  final String svgAsset;
  final JiggMotion motion;
  final Color iconAccent;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool isSoundsMasterToggle;
  final Widget? leading;

  @override
  ConsumerState<_ProfileToggleRow> createState() => _ProfileToggleRowState();
}

class _ProfileToggleRowState extends ConsumerState<_ProfileToggleRow> {
  final JiggIconController _iconCtrl = JiggIconController();

  @override
  void dispose() {
    _iconCtrl.dispose();
    super.dispose();
  }

  void _toggle(bool next) {
    widget.onChanged(next);
    JiggFeedback.playToggle(
      ref,
      enabled: next,
      isSoundsMasterToggle: widget.isSoundsMasterToggle,
    );
    _iconCtrl.jiggle();
  }

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      return AppleXSettingsRow(
        title: widget.title,
        subtitle: widget.subtitle,
        leading: widget.leading,
        onTap: () => _toggle(!widget.value),
        trailing: SkiftLuxurySwitch(
          value: widget.value,
          semanticsLabel: widget.title,
          onChanged: _toggle,
        ),
      );
    }
    if (context.tokens.isClassic) {
      return ClassicSettingCard(
        artwork: widget.svgAsset,
        title: widget.title,
        value: widget.value,
        onChanged: _toggle,
      );
    }
    final isMR = context.tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor = SoundLabMinimalPalette.primaryText(context);
    final classicTitleColor =
        isDark ? const Color(0xFFF2F2F7) : const Color(0xFF111114);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _toggle(!widget.value),
        borderRadius: BorderRadius.circular(isMR ? 16 : 0),
        splashColor: effectiveColor.withAlpha(16),
        highlightColor: effectiveColor.withAlpha(8),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isMR ? 14 : 16,
            vertical: isMR ? 12 : 11.5,
          ),
          child: Row(
            children: [
              isMR
                  ? Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: MinxPalette.elevatedFill(context),
                        borderRadius: BorderRadius.circular(8.5),
                      ),
                      child: Center(
                        child: widget.leading ??
                            JiggIcon(
                              svgAsset: widget.svgAsset,
                              color: effectiveColor,
                              size: 19,
                              motion: widget.motion,
                              controller: _iconCtrl,
                            ),
                      ),
                    )
                  : _SettingsIconTile(
                      tint: widget.iconAccent,
                      child: Center(
                        child: widget.leading ??
                            JiggIcon(
                              svgAsset: widget.svgAsset,
                              svgStringOverride:
                                  ClassicSettingsIcons.resolveSvg(
                                svgAsset: widget.svgAsset,
                                title: widget.title,
                              ),
                              color: ClassicSettingsIcons.iconColor(context),
                              size: 20,
                              motion: widget.motion,
                              controller: _iconCtrl,
                            ),
                      ),
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: isMR
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -0.2,
                              color: MinxPalette.label(context),
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            widget.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: MinxPalette.secondaryLabel(context),
                            ),
                          ),
                        ],
                      )
                    : Text(
                        widget.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -0.15,
                          color: classicTitleColor,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              SkiftLuxurySwitch(
                value: widget.value,
                semanticsLabel: widget.title,
                onChanged: _toggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsToggleRow extends ConsumerWidget {
  const _SettingsToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  void _toggle(WidgetRef ref, bool next) {
    onChanged(next);
    JiggFeedback.playToggle(ref, enabled: next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (context.tokens.isAppleX) {
      return AppleXSettingsRow(
        title: title,
        subtitle: subtitle,
        showIcon: false,
        horizontalPadding: 16,
        onTap: () => _toggle(ref, !value),
        trailing: SkiftLuxurySwitch(
          value: value,
          semanticsLabel: title,
          onChanged: (next) => _toggle(ref, next),
        ),
      );
    }
    if (context.tokens.isClassic) {
      return ClassicSettingCard(
        title: title,
        detail: subtitle,
        value: value,
        onChanged: (next) => _toggle(ref, next),
      );
    }
    final isMR = context.tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = MinxPalette.label(context);
    final classicTitleColor =
        isDark ? const Color(0xFFF2F2F7) : const Color(0xFF111114);
    final subtitleColor = isMR
        ? MinxPalette.secondaryLabel(context)
        : context.tokens.inkMuted;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _toggle(ref, !value),
        borderRadius: BorderRadius.circular(isMR ? 16 : 0),
        splashColor: fg.withAlpha(16),
        highlightColor: fg.withAlpha(8),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: isMR ? 13 : 12,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        letterSpacing: isMR ? -0.2 : -0.15,
                        color: isMR ? fg : classicTitleColor,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: subtitleColor,
                          height: 1.32,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 14),
              if (context.tokens.isMaterial3Expressive)
                ExpressiveSettingsSwitch(
                  value: value,
                  onChanged: (next) => _toggle(ref, next),
                )
              else
                SkiftLuxurySwitch(
                  value: value,
                  semanticsLabel: title,
                  onChanged: (next) => _toggle(ref, next),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dual-card Sound Source selector (YT Music vs SoundCloud) for Account & Menu.
class SoundSourceSelector extends ConsumerWidget {
  const SoundSourceSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeSource = ref.watch(
      appSettingsProvider.select((s) => s.preferredSoundSource),
    );
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final animDuration =
        reduceMotion || MediaQuery.disableAnimationsOf(context)
            ? Duration.zero : const Duration(milliseconds: 260);

    const options = [
      (
        source: PreferredSoundSource.ytMusic,
        title: 'YT Music',
        svgAsset: 'assets/icons/yt_music.svg',
      ),
      (
        source: PreferredSoundSource.soundCloud,
        title: 'SoundCloud',
        svgAsset: 'assets/icons/soundcloud.svg',
      ),
    ];

    void select(PreferredSoundSource source) {
      JiggFeedback.playTap(ref);
      if (source == activeSource) return;
      ref.read(homeSelectedGenreProvider.notifier).state = null;
      ref.read(appSettingsProvider.notifier).setPreferredSoundSource(source);
    }

    if (tokens.isAppleX) {
      return AppleXSettingsGroup(
        key: const Key('profile_sound_source_selector'),
        children: [
          for (final opt in options)
            Semantics(
              selected: activeSource == opt.source,
              button: true,
              child: AppleXSettingsRow(
                key: Key('sound_source_option_${opt.source.name}'),
                title: opt.title,
                leading: SizedBox.square(
                  dimension: 30,
                  child: Center(
                    child: buildInlineOrAssetSvg(opt.svgAsset, size: 26),
                  ),
                ),
                onTap: () => select(opt.source),
                trailing: activeSource == opt.source
                    ? Icon(
                        CupertinoIcons.check_mark,
                        size: 21,
                        color: AppleXSettings.accent(context),
                      )
                    : const SizedBox(width: 21),
              ),
            ),
        ],
      );
    }

    return Stack(
      key: const Key('profile_sound_source_selector'),
      children: [
        Positioned.fill(
          child: AnimatedAlign(
            duration: animDuration,
            curve: Curves.easeOutCubic,
            alignment: activeSource == options.first.source
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF404045) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x20000000),
                      offset: Offset(0, 1),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (final opt in options)
            Expanded(
              child: Builder(
                builder: (_) {
                  final active = activeSource == opt.source;
                  return Semantics(
                    selected: active,
                    button: true,
                    label: '${opt.title} sound source',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        key: Key('sound_source_option_${opt.source.name}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => select(opt.source),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              buildInlineOrAssetSvg(
                                opt.svgAsset,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  opt.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.titleSmall?.copyWith(
                                    fontSize: 13,
                                    fontWeight: active
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    letterSpacing: -0.2,
                                    color: active ? tokens.ink : tokens.inkMuted,
                                  ),
                                ),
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
      ],
    );
  }
}

String _playerAppearanceSummary(AppSettingsState settings) {
  final player = settings.playerAppearance;
  if (!settings.uiStyle.isAppleX) return player.subtitle;
  return player == MusicPlayerAppearance.classic
      ? '${player.label} · ${settings.classicPlayerStyle.label}'
      : player.label;
}

class _AppearancePage extends ConsumerWidget {
  const _AppearancePage();

  void _openSection(
    BuildContext context, {
    required String title,
    required String sectionKey,
    required Widget child,
  }) {
    ProfileMenuSheet._pushFullScreen(
      context,
      _AppearanceSubPage(
        title: title,
        pageKey: Key(sectionKey),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final settings = ref.watch(appSettingsProvider);
    final isMinx = settings.uiStyle.isMinxM3e;
    final appleX = settings.uiStyle.isAppleX || context.tokens.isAppleX;
    final fontRow = _IntegrationNavRow(
      key: const Key('appearance_btn_font'),
      svgAsset: kSettingsAppFontIconAsset,
      outlineIcon: true,
      title: 'App Font',
      subtitle: appleX ? settings.fontFamily.label : settings.fontFamily.caption,
      onTap: () => _openSection(
        context,
        title: 'App Font',
        sectionKey: 'appearance_section_font',
        child: const AppFontSelector(),
      ),
    );

    return Scaffold(
      key: const Key('appearance_sheet'),
      backgroundColor: _settingsCanvasBg(context),
      body: SafeArea(
        child: Column(
          children: [
            _FullScreenMenuHeader(
              title: 'Appearance',
              closeLabel: 'Close appearance',
              onClose: () {
                JiggFeedback.playTap(ref);
                ProfileMenuSheet._safePop(context);
              },
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
                physics: SkiftScrollPhysics.sheet,
                children: [
                  _MenuGroupCard(
                    dividerIndent: 52,
                    children: [
                      _IntegrationNavRow(
                        key: const Key('appearance_btn_ui_style'),
                        svgAsset: kSettingsUiStyleIconAsset,
                        outlineIcon: true,
                        title: 'UI Style',
                        subtitle: appleX ? settings.uiStyle.label : settings.uiStyle.subtitle,
                        onTap: () => _openSection(
                          context,
                          title: 'UI Style',
                          sectionKey: 'appearance_section_ui_style',
                          child: const AppUiStyleSelector(),
                        ),
                      ),
                      _IntegrationNavRow(
                        key: const Key('appearance_btn_theme'),
                        svgAsset: '',
                        icon: switch (themeMode) {
                          ThemeMode.light => Icons.light_mode_rounded,
                          ThemeMode.dark => Icons.dark_mode_rounded,
                          ThemeMode.system => Icons.contrast_rounded,
                        },
                        iconColor: switch (themeMode) {
                          ThemeMode.light =>
                            Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFFDFB885)
                                : const Color(0xFF9E753E),
                          ThemeMode.dark =>
                            Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFFA9A2E6)
                                : const Color(0xFF635CA8),
                          ThemeMode.system =>
                            Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFFB59AE8)
                                : const Color(0xFF7B5FB8),
                        },
                        outlineIcon: true,
                        title: 'Theme',
                        subtitle: themeMode.name[0].toUpperCase() +
                            themeMode.name.substring(1),
                        onTap: () => _openSection(
                          context,
                          title: 'Theme',
                          sectionKey: 'appearance_section_theme',
                          child: const ThemeModeSelector(),
                        ),
                      ),
                      if (appleX) fontRow,
                      if (appleX)
                        _IntegrationNavRow(
                          key: const Key('appearance_btn_font_size'),
                          svgAsset: kSettingsFontSizeIconAsset,
                          title: 'Font Size',
                          subtitle: settings.appleXFontSize.label,
                          onTap: () => _openSection(
                            context,
                            title: 'Font Size',
                            sectionKey: 'appearance_section_font_size',
                            child: const AppleXFontSizeSelector(),
                          ),
                        ),
                      _IntegrationNavRow(
                        key: const Key('appearance_btn_player_tweaks'),
                        svgAsset: '',
                        icon: Icons.tune_rounded,
                        title: 'Personalization',
                        subtitle: 'App icon, names, lock screen & covers',
                        onTap: () => ProfileMenuSheet._pushFullScreen(context, const MusicTweaksPage()),
                      ),
                      _IntegrationNavRow(
                        key: const Key('appearance_btn_player'),
                        svgAsset: kSettingsPlayerAppearanceIconAsset,
                        outlineIcon: true,
                        title: 'Music Player Appearance',
                        subtitle: _playerAppearanceSummary(settings),
                        onTap: () => _openSection(
                          context,
                          title: 'Music Player Appearance',
                          sectionKey: 'appearance_section_player',
                          child: const PlayerAppearanceSettings(),
                        ),
                      ),
                      _IntegrationNavRow(
                        key: const Key('appearance_btn_nav'),
                        enabled: !appleX,
                        svgAsset: kSettingsNavigationMenuIconAsset,
                        outlineIcon: true,
                        title: 'Navigation Menu',
                        subtitle: settings.navigationBarStyle.subtitle,
                        onTap: () => _openSection(
                          context,
                          title: 'Navigation Menu',
                          sectionKey: 'appearance_section_nav',
                          child: const NavigationBarStyleSelector(),
                        ),
                      ),
                      _IntegrationNavRow(
                        key: const Key('appearance_btn_palette'),
                        svgAsset: kSettingsColorSchemeIconAsset,
                        outlineIcon: true,
                        enabled: !isMinx && !appleX,
                        badge: isMinx ? 'AUTO' : null,
                        title: 'Color Palette',
                        subtitle: isMinx
                            ? 'Disabled · Auto-configured by MinX-M3E'
                            : (settings.minimalColorScheme
                                ? (context.tokens.isClassic ? 'Warm Minimal' : 'Minimal monochrome')
                                : settings.colorScheme.label),
                        onTap: () => ProfileMenuSheet._pushFullScreen(
                          context,
                          const _SettingsColorSchemePage(fromAppearance: true),
                        ),
                      ),
                      if (!appleX) fontRow,
                      if (!appleX)
                        _IntegrationNavRow(
                          key: const Key('appearance_btn_font_size'),
                          svgAsset: kSettingsFontSizeIconAsset,
                          outlineIcon: true,
                          title: 'Font Size',
                          subtitle: settings.appleXFontSize.label,
                          onTap: () => _openSection(
                            context,
                            title: 'Font Size',
                            sectionKey: 'appearance_section_font_size',
                            child: const AppleXFontSizeSelector(),
                          ),
                        ),
                      if (!appleX)
                        _IntegrationNavRow(
                          key: const Key('appearance_btn_screen_size'),
                          svgAsset: '',
                          icon: Icons.aspect_ratio_rounded,
                          outlineIcon: true,
                          title: 'Screen Size',
                          subtitle: settings.screenSize.caption,
                          onTap: () => _openSection(
                            context,
                            title: 'Screen Size',
                            sectionKey: 'appearance_section_screen_size',
                            child: const ScreenSizeSelector(),
                          ),
                        ),
                      _IntegrationNavRow(
                        key: const Key('appearance_btn_icons'),
                        svgAsset: kSettingsUiIconsIconAsset,
                        outlineIcon: true,
                        enabled: !isMinx && !appleX,
                        badge: isMinx ? 'AUTO' : null,
                        title: 'UI Icons',
                        subtitle: isMinx
                            ? 'Disabled · Auto-configured by MinX-M3E'
                            : settings.iconFamily.caption,
                        onTap: () => _openSection(
                          context,
                          title: 'UI Icons',
                          sectionKey: 'appearance_section_icons',
                          child: const AppIconSelector(),
                        ),
                      ),
                    ],
                  ),
                  if (isMinx) ...[
                    const SizedBox(height: 12),
                    Container(
                      key: const Key('appearance_minx_disabled_notice'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: MinxPalette.groupedSurface(context),
                        borderRadius: BorderRadius.circular(
                          MinxPalette.isExpressive(context) ? 18 : 14,
                        ),
                        border: Border.all(
                          color: MinxPalette.glassBorder(context),
                          width: 0.75,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.info_outline_rounded,
                              size: 17,
                              color: MinxPalette.secondaryLabel(context),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Color Palette, Minimal Color, and UI Icons are disabled because MinX-M3E uses its own auto-configured icons and color scheme. You can customize them inside UI Style.',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: MinxPalette.secondaryLabel(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      appleX
                          ? 'AppleX sets the locked options. Switch UI styles to customize them.'
                          : 'Your theme, navigation menu, font, UI icons, and color palette are saved locally and applied live across Home, Player, Library, Radio, and Sound Lab.',
                      style: context.text.bodySmall?.copyWith(height: 1.5),
                    ),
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

class _AppearanceSubPage extends ConsumerWidget {
  const _AppearanceSubPage({
    required this.pageKey,
    required this.title,
    required this.child,
    this.closeLabel = 'Back',
    this.highlightSelector = false,
  });

  final Key pageKey;
  final String title;
  final String closeLabel;
  final Widget child;
  final bool highlightSelector;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.tokens;
    return Scaffold(
      key: pageKey,
      backgroundColor:
          colors.isAppleX ? AppleXSettings.canvas(context) : colors.canvas,
      appBar: colors.isAppleX
          ? AppleXSettingsHeader(
              title: title,
              closeLabel: closeLabel,
              onClose: () {
                JiggFeedback.playTap(ref);
                ProfileMenuSheet._safePop(context);
              },
            )
          : AppBar(
              backgroundColor: colors.canvas,
              foregroundColor: colors.ink,
              leading: Semantics(
                label: closeLabel,
                child: IconButton(
                  tooltip: closeLabel == 'Back' ? 'Back' : null,
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () {
                    JiggFeedback.playTap(ref);
                    ProfileMenuSheet._safePop(context);
                  },
                ),
              ),
              titleSpacing: 8,
              centerTitle: true,
              actions: const [SizedBox(width: 48)],
              title: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  style: context.text.titleLarge?.copyWith(
                    fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -.45,
                  ),
                ),
              ),
            ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          physics: SkiftScrollPhysics.sheet,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: _SettingsHighlightTarget(
                  active: highlightSelector,
                  targetId: 'selector',
                  borderRadius: BorderRadius.circular(18),
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsColorSchemePage extends ConsumerWidget {
  const _SettingsColorSchemePage({this.highlightId, this.fromAppearance = false});

  final String? highlightId;
  final bool fromAppearance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final minx = settings.uiStyle.isMinxM3e;
    final prefix = fromAppearance ? 'appearance' : 'app_settings';
    if (settings.uiStyle.isAppleX || context.tokens.isAppleX) {
      return const _AppearanceSubPage(
        pageKey: Key('apple_x_palette_locked'),
        title: 'Color Palette',
        closeLabel: 'Back',
        child: AppearanceNote('AppleX sets the color palette automatically.'),
      );
    }

    Widget target(String id, Widget child, {bool classicOnly = false}) {
      final disabled = classicOnly && minx;
      return _SettingsHighlightTarget(
        active: highlightId == id,
        targetId: id,
        child: disabled
            ? Semantics(
                enabled: false,
                child: ExcludeFocus(
                  child: IgnorePointer(child: Opacity(opacity: .48, child: child)),
                ),
              )
            : child,
      );
    }

    return _AppearanceSubPage(
      title: fromAppearance ? 'Color Palette' : 'Color Scheme & OLED',
      closeLabel: fromAppearance ? 'Back' : 'Close color scheme',
      pageKey: Key(fromAppearance ? 'appearance_section_palette' : 'settings_page_color_scheme'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppearanceSample(showProgress: true),
          if (minx)
            AppearanceNote(
              'MinX-M3E manages colors and dark backgrounds in UI Style.',
              key: Key('${prefix}_palette_minx_notice'),
            ),
          const SizedBox(height: 16),
          target('feature_color_palette', const AppColorSchemeSelector(), classicOnly: true),
          const SizedBox(height: 16),
          AppearanceGroup(
            children: [
              target(
                'feature_minimal_color',
                AppearanceToggle(
                  'Minimal Color',
                  settings.minimalColorScheme,
                  ctrl.setMinimalColorScheme,
                  key: Key('${prefix}_minimal_color_scheme_toggle'),
                  hint: 'Use black and white accents.',
                ),
                classicOnly: true,
              ),
            ],
          ),
          if (settings.minimalColorScheme && !minx) ...[
            const SizedBox(height: 18),
            const MinimalFeatureColorsSelector(),
          ],
        ],
      ),
    );
  }
}

class _AppSettingsPage extends ConsumerStatefulWidget {
  const _AppSettingsPage({required this.focusSearch});

  final bool focusSearch;

  @override
  ConsumerState<_AppSettingsPage> createState() => _AppSettingsPageState();
}

class _AppSettingsPageState extends ConsumerState<_AppSettingsPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_handleSearchChanged);
    _searchFocusNode.addListener(_handleFocusChanged);
  }

  void _handleSearchChanged() {
    final next = _searchController.text;
    if (next != _query && mounted) {
      setState(() => _query = next);
    }
  }

  void _handleFocusChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _clearAndUnfocus() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    if (_query.isNotEmpty && mounted) {
      setState(() => _query = '');
    }
  }

  @override
  void dispose() {
    _searchController.removeListener(_handleSearchChanged);
    _searchFocusNode.removeListener(_handleFocusChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  int? _searchScore(
    String normalizedQuery, {
    required String title,
    required String subtitle,
    required String parent,
    required String keywords,
  }) {
    if (normalizedQuery.isEmpty) return null;
    final tokens =
        normalizedQuery.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    final titleLower = title.toLowerCase();
    final subLower = subtitle.toLowerCase();
    final parentLower = parent.toLowerCase();
    final haystack = '$titleLower $subLower $parentLower ${keywords.toLowerCase()}';
    for (final token in tokens) {
      if (!haystack.contains(token)) return null;
    }
    if (titleLower == normalizedQuery) return 0;
    if (titleLower.startsWith(normalizedQuery)) return 1;
    final titleWords = titleLower.split(RegExp(r'[\s/\-&]+'));
    if (titleWords.any((w) => w.startsWith(normalizedQuery))) return 2;
    if (titleLower.contains(normalizedQuery)) return 3;
    if (subLower.contains(normalizedQuery)) return 4;
    if (keywords.toLowerCase().contains(normalizedQuery)) return 5;
    return 6;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fx = ref.watch(audioFxProvider);
    final settings = ref.watch(appSettingsProvider);
    final integrations = ref.watch(integrationsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normalizedQuery = _query.trim().toLowerCase();
    final appleX = settings.uiStyle.isAppleX || tokens.isAppleX;

    final colorSummary = tokens.isMaterial3Expressive
        ? tokens.minxM3eColorScheme.label
        : settings.minimalColorScheme
        ? (context.tokens.isClassic ? 'Warm Minimal' : 'Minimal Monochrome')
        : settings.colorScheme.label;
    final playbackSummary = <String>[
      if (settings.gaplessPlayback) 'Gapless',
      if (settings.crossfadeSeconds > 0) 'Crossfade ${settings.crossfadeSeconds}s',
      if (settings.replayGainMode != ReplayGainMode.off)
        'ReplayGain ${settings.replayGainMode.label}',
      if (settings.videoModeEnabled) 'Video On',
    ].join(' · ');
    final soundsSummary = <String>[
      settings.soundsEnabled ? 'Sounds On' : 'Sounds Off',
      settings.hapticsEnabled ? 'Haptics On' : 'Haptics Off',
      if (settings.reduceMotion) 'Reduced Motion',
    ].join(' · ');

    void openSection(Widget page) {
      JiggFeedback.playTap(ref);
      _searchFocusNode.unfocus();
      ProfileMenuSheet._pushFullScreen(context, page);
    }

    Widget playerAppearancePage({bool highlight = false}) =>
        _AppearanceSubPage(
          pageKey: const Key('settings_page_player_appearance'),
          title: 'Music Player Appearance',
          closeLabel: 'Close music player appearance',

          highlightSelector: highlight,
          child: const PlayerAppearanceSettings(),
        );

    Widget navigationMenuPage({bool highlight = false}) =>
        _AppearanceSubPage(
          pageKey: const Key('settings_page_navigation_menu'),
          title: 'Navigation Menu',
          closeLabel: 'Close navigation menu',

          highlightSelector: highlight,
          child: const NavigationBarStyleSelector(),
        );

    Widget appFontPage({bool highlight = false}) => _AppearanceSubPage(
          pageKey: const Key('settings_page_app_font'),
          title: 'App Font',
          closeLabel: 'Close app font',

          highlightSelector: highlight,
          child: const AppFontSelector(),
        );

    Widget fontSizePage() => const _AppearanceSubPage(
          pageKey: Key('settings_page_font_size'),
          title: 'Font Size',
          closeLabel: 'Close font size',
          child: AppleXFontSizeSelector(),
        );

    Widget screenSizePage({bool highlight = false}) => _AppearanceSubPage(
          pageKey: const Key('settings_page_screen_size'),
          title: 'Screen Size',
          closeLabel: 'Close screen size',

          highlightSelector: highlight,
          child: const ScreenSizeSelector(),
        );

    Widget uiIconsPage({bool highlight = false}) => _AppearanceSubPage(
          pageKey: const Key('settings_page_ui_icons'),
          title: 'UI Icons',
          closeLabel: 'Close UI icons',

          highlightSelector: highlight,
          child: const AppIconSelector(),
        );

    final discordSubtitle = switch (integrations.discordStatus) {
      DiscordRpcStatus.connected => integrations.discordUsername.isNotEmpty
          ? 'Live as ${integrations.discordUsername}'
          : 'Sharing on Discord',
      DiscordRpcStatus.ready => 'Ready to share when playing',
      DiscordRpcStatus.connecting => 'Connecting...',
      DiscordRpcStatus.error => integrations.discordError.isNotEmpty
          ? integrations.discordError
          : 'Discord connection error',
      DiscordRpcStatus.disconnected => integrations.discordConfigured
          ? 'Configured (Paused)'
          : 'Display live "Listening to Skift" status',
    };
    final lastFmSubtitle = integrations.lastFmConnected
        ? (integrations.lastFmEnabled
            ? 'Connected as ${integrations.lastFmUsername} · ${integrations.lastFmScrobbleCount} scrobbles'
            : 'Connected (Paused)')
        : 'Track plays automatically on Last.fm';
    final listenBrainzSubtitle = integrations.listenBrainzConnected
        ? (integrations.listenBrainzEnabled
            ? 'Connected as ${integrations.listenBrainzUsername} · ${integrations.listenBrainzScrobbleCount} listens'
            : 'Connected (Paused)')
        : 'Open-source scrobbling with your User Token';
    final widgetSubtitle = integrations.activeHomeWidgetCount > 0
        ? '${integrations.activeHomeWidgetCount} active widget(s) on your home screen'
        : 'Pin a Now Playing card with artwork & controls';

    final listChildren = <Widget>[];
    var hasResults = true;

    if (normalizedQuery.isEmpty) {
      final fontRow = _IntegrationNavRow(
        key: const Key('settings_section_app_font_btn'),
        svgAsset: kSettingsAppFontIconAsset,
        iconColor: const Color(0xFF23AF9C),
        outlineIcon: true,
        title: 'App Font',
        subtitle: appleX ? settings.fontFamily.label : settings.fontFamily.caption,
        onTap: () => openSection(appFontPage()),
      );
      listChildren.addAll([
        const _SectionLabel('APPEARANCE & THEME'),
        const SizedBox(height: 8),
        const ThemeModeSelector(compact: true),
        const SizedBox(height: 18),
        const _SectionLabel('CUSTOMIZATION'),
        const SizedBox(height: 8),
        _MenuGroupCard(
          dividerIndent: 52,
          children: [
            if (appleX) fontRow,
            if (appleX)
              _IntegrationNavRow(
                key: const Key('settings_section_font_size_btn'),
                svgAsset: kSettingsFontSizeIconAsset,
                title: 'Font Size',
                subtitle: settings.appleXFontSize.label,
                onTap: () => openSection(fontSizePage()),
              ),
            _IntegrationNavRow(
              key: const Key('settings_section_player_appearance_btn_tweaks'),
              svgAsset: '',
              icon: Icons.tune_rounded,
              title: 'Personalization',
              subtitle: 'App icon, names, lock screen & covers',
              onTap: () => openSection(const MusicTweaksPage()),
            ),
            _IntegrationNavRow(
              key: const Key('settings_section_player_appearance_btn'),
              svgAsset: kSettingsPlayerAppearanceIconAsset,
              iconColor: const Color(0xFFEF6487),
              outlineIcon: true,
              title: 'Music Player Appearance',
              subtitle: _playerAppearanceSummary(settings),
              onTap: () => openSection(playerAppearancePage()),
            ),
            _IntegrationNavRow(
              key: const Key('settings_section_navigation_menu_btn'),
              enabled: !appleX,
              svgAsset: kSettingsNavigationMenuIconAsset,
              iconColor: const Color(0xFF519CF2),
              outlineIcon: true,
              title: 'Navigation Menu',
              subtitle: settings.navigationBarStyle.subtitle,
              onTap: () => openSection(navigationMenuPage()),
            ),
            _IntegrationNavRow(
              key: const Key('settings_section_color_scheme_btn'),
              enabled: !appleX,
              svgAsset: kSettingsColorSchemeIconAsset,
              iconColor: const Color(0xFFAF79F6),
              outlineIcon: true,
              title: 'Color Scheme & OLED',
              subtitle: colorSummary,
              onTap: () => openSection(const _SettingsColorSchemePage()),
            ),
            if (!appleX) fontRow,
            if (!appleX)
              _IntegrationNavRow(
                key: const Key('settings_section_font_size_btn'),
                svgAsset: kSettingsFontSizeIconAsset,
                iconColor: const Color(0xFF23AF9C),
                outlineIcon: true,
                title: 'Font Size',
                subtitle: settings.appleXFontSize.label,
                onTap: () => openSection(fontSizePage()),
              ),
            if (!appleX)
              _IntegrationNavRow(
                key: const Key('settings_section_screen_size_btn'),
                svgAsset: '',
                icon: Icons.aspect_ratio_rounded,
                iconColor: const Color(0xFF519CF2),
                outlineIcon: true,
                title: 'Screen Size',
                subtitle: settings.screenSize.caption,
                onTap: () => openSection(screenSizePage()),
              ),
            _IntegrationNavRow(
              key: const Key('settings_section_ui_icons_btn'),
              svgAsset: kSettingsUiIconsIconAsset,
              iconColor: const Color(0xFFEC7592),
              outlineIcon: true,
              enabled: !settings.uiStyle.isMinxM3e && !appleX,
              badge: settings.uiStyle.isMinxM3e ? 'AUTO' : null,
              title: 'UI Icons',
              subtitle: settings.uiStyle.isMinxM3e
                  ? 'Disabled · Auto-configured by MinX-M3E'
                  : settings.iconFamily.caption,
              onTap: () => openSection(uiIconsPage()),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const _SectionLabel('AUDIO, PLAYBACK & STORAGE'),
        const SizedBox(height: 8),
        _MenuGroupCard(
          dividerIndent: 52,
          children: [
            _IntegrationNavRow(
              key: const Key('settings_section_audio_quality_btn'),
              svgAsset: kSettingsAudioQualityIconAsset,
              iconColor: const Color(0xFFF1B347),
              outlineIcon: true,
              title: 'Audio & Stream Quality',
              subtitle:
                  '${fx.quality.shortLabel} · Effect: ${fx.effectStatusLabel}',
              onTap: () => openSection(const _SettingsAudioQualityPage()),
            ),
            Consumer(
              builder: (context, ref, _) {
                final extState = ref.watch(audioProviderExtensionsProvider);
                final activeAddons = extState.enabledAddonCount;
                return _IntegrationNavRow(
                  key: const Key('settings_section_provider_extensions_btn'),
                  svgAsset: kSettingsProviderExtensionsIconAsset,
                  outlineIcon: true,
                  title: 'Provider Extensions',
                  subtitle: activeAddons > 0
                      ? '$activeAddons addon${activeAddons == 1 ? '' : 's'} active · ${extState.enabledBuiltInCount} built-in'
                      : '${extState.enabledBuiltInCount} built-in · Add external HTTP addon URLs',
                  badge: activeAddons > 0 ? '$activeAddons' : null,
                  onTap: () => openSection(const AudioProviderExtensionsPage()),
                );
              },
            ),
            _IntegrationNavRow(
              key: const Key('settings_section_playback_btn'),
              svgAsset: kSettingsPlaybackIconAsset,
              iconColor: const Color(0xFF42C88B),
              outlineIcon: true,
              title: 'Playback & Transitions',
              subtitle: playbackSummary.isEmpty
                  ? 'Gapless, crossfade, ReplayGain, seek & volume guard'
                  : playbackSummary,
              onTap: () => openSection(const _SettingsPlaybackPage()),
            ),
            _IntegrationNavRow(
              key: const Key('settings_section_player_experience_btn'),
              svgAsset: kSettingsPlayerAppearanceIconAsset,
              outlineIcon: true,
              title: 'Player, Gestures & Lyrics',
              subtitle:
                  '${settings.playerShowTotalDuration ? 'Total Duration' : 'Time Remaining'} · Double-Tap ${settings.playerDoubleTapAction.shortLabel} · Lyrics ${(settings.lyricsFontScale * 100).round()}%',
              onTap: () => openSection(const _SettingsPlayerExperiencePage()),
            ),
            _IntegrationNavRow(
              key: const Key('settings_section_sounds_motion_btn'),
              svgAsset: kSettingsSoundsMotionIconAsset,
              iconColor: const Color(0xFFAF79F6),
              outlineIcon: true,
              title: 'Sounds & Motion',
              subtitle: soundsSummary,
              onTap: () => openSection(const _SettingsSoundsMotionPage()),
            ),
            _IntegrationNavRow(
              key: const Key('settings_section_storage_btn'),
              svgAsset: kSettingsStorageIconAsset,
              iconColor: const Color(0xFF519CF2),
              outlineIcon: true,
              title: 'Storage, Offline & Backup',
              subtitle:
                  '${settings.offlineMode ? 'Offline Only' : 'Online'} · ${settings.cellularDataSaver ? 'Data Saver' : 'Full Quality'}',
              onTap: () => openSection(const _SettingsStoragePage()),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const _SectionLabel('INTEGRATIONS & WIDGET'),
        const SizedBox(height: 8),
        _MenuGroupCard(
          dividerIndent: 52,
          children: [
            _IntegrationNavRow(
              key: const Key('settings_lastfm_row'),
              svgAsset: kIntegrationLastFmIconAsset,
              outlineIcon: true,
              title: 'Last.fm Scrobbling',
              subtitle: lastFmSubtitle,
              badge: integrations.isLastFmActive ? 'ON' : null,
              onTap: () {
                JiggFeedback.playTap(ref);
                _searchFocusNode.unfocus();
                LastFmSetupSheet.show(context);
              },
            ),
            _IntegrationNavRow(
              key: const Key('settings_listenbrainz_row'),
              svgAsset: kIntegrationListenBrainzIconAsset,
              outlineIcon: true,
              title: 'ListenBrainz',
              subtitle: listenBrainzSubtitle,
              badge: integrations.isListenBrainzActive ? 'ON' : null,
              onTap: () {
                JiggFeedback.playTap(ref);
                _searchFocusNode.unfocus();
                ListenBrainzSetupSheet.show(context);
              },
            ),
            _IntegrationNavRow(
              key: const Key('settings_discord_rpc_row'),
              svgAsset: kIntegrationDiscordIconAsset,
              outlineIcon: true,
              title: 'Discord Rich Presence',
              subtitle: discordSubtitle,
              badge: integrations.discordStatus == DiscordRpcStatus.connected
                  ? 'LIVE'
                  : null,
              onTap: () {
                JiggFeedback.playTap(ref);
                _searchFocusNode.unfocus();
                DiscordRpcSetupSheet.show(context);
              },
            ),
            _IntegrationNavRow(
              key: const Key('settings_home_widget_row'),
              svgAsset: kIntegrationHomeWidgetIconAsset,
              outlineIcon: true,
              title: 'Home-Screen Music Widget',
              subtitle: widgetSubtitle,
              badge: integrations.activeHomeWidgetCount > 0
                  ? '${integrations.activeHomeWidgetCount}'
                  : null,
              onTap: () {
                JiggFeedback.playTap(ref);
                _searchFocusNode.unfocus();
                HomeWidgetSetupSheet.show(context);
              },
            ),
          ],
        ),
        const SizedBox(height: 18),
        const _SectionLabel('MISCELLANEOUS'),
        const SizedBox(height: 8),
        _MenuGroupCard(
          dividerIndent: 52,
          children: [
            _IntegrationNavRow(
              key: const Key('settings_section_misc_btn'),
              svgAsset: kSettingsMiscIconAsset,
              outlineIcon: true,
              title: 'Miscellaneous',
              subtitle:
                  'Display, search, lyrics, privacy & diagnostics',
              onTap: () => openSection(const _SettingsMiscPage()),
            ),
          ],
        ),
      ]);
    } else {
      final index = <({
        String id,
        String title,
        String subtitle,
        String parent,
        String keywords,
        String svgAsset,
        bool outlineIcon,
        bool isSection,
        String? badge,
        VoidCallback onTap,
      })>[
        // --- Top-level sections ---
        (
          id: 'music_tweaks',
          title: 'Personalization',
          subtitle: 'App icon, names, lock screen & covers',
          parent: 'Customization',
          keywords: 'music tweaks launcher app icon restart lowercase uppercase capitalization title artist lockscreen privacy artwork thumbnails listening screen clock controls',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(const MusicTweaksPage()),
        ),
        (
          id: 'section_player_appearance',
          title: 'Music Player Appearance',
          subtitle: _playerAppearanceSummary(settings),
          parent: 'Customization',
          keywords: 'player layout deck now playing appearance',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(playerAppearancePage()),
        ),
        if (!appleX)
          (
            id: 'section_navigation_menu',
            title: 'Navigation Menu',
            subtitle: settings.navigationBarStyle == NavigationBarStyle.classic
                ? '${settings.navigationBarStyle.label} · ${settings.classicNavBarSurface.label}'
                : settings.navigationBarStyle.subtitle,
            parent: 'Customization',
            keywords:
                'bottom navigation bar style classic plain liquid glass blur dock pill',
            svgAsset: kSettingsNavigationMenuIconAsset,
            outlineIcon: true,
            isSection: true,
            badge: null,
            onTap: () => openSection(navigationMenuPage()),
          ),
        if (!appleX)
          (
            id: 'section_color_scheme',
            title: 'Color Scheme & OLED',
            subtitle: colorSummary,
            parent: 'Customization',
            keywords: 'color theme palette oled',
            svgAsset: kSettingsColorSchemeIconAsset,
            outlineIcon: true,
            isSection: true,
            badge: null,
            onTap: () => openSection(const _SettingsColorSchemePage()),
          ),
        (
          id: 'section_app_font',
          title: 'App Font',
          subtitle: settings.fontFamily.caption,
          parent: 'Customization',
          keywords: 'typography font text',
          svgAsset: kSettingsAppFontIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(appFontPage()),
        ),
        (
          id: 'section_font_size',
          title: 'Font Size',
          subtitle: settings.appleXFontSize.label,
          parent: 'Customization',
          keywords: 'text size font scaling larger smaller accessibility 90% 100% 110% 120%',
          svgAsset: kSettingsFontSizeIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(fontSizePage()),
        ),
        if (!appleX)
          (
            id: 'section_screen_size',
            title: 'Screen Size',
            subtitle: settings.screenSize.caption,
            parent: 'Customization',
            keywords: 'screen size dpi scale zoom 75% 100% 125% wider compact larger accessibility eye',
            svgAsset: kSettingsAppFontIconAsset,
            outlineIcon: true,
            isSection: true,
            badge: null,
            onTap: () => openSection(screenSizePage()),
          ),
        if (!appleX)
          (
            id: 'section_ui_icons',
            title: 'UI Icons',
            subtitle: settings.iconFamily.caption,
            parent: 'Customization',
            keywords: 'icon family vector glyphs',
            svgAsset: kSettingsUiIconsIconAsset,
            outlineIcon: true,
            isSection: true,
            badge: null,
            onTap: () => openSection(uiIconsPage()),
          ),
        (
          id: 'section_audio_quality',
          title: 'Audio & Stream Quality',
          subtitle:
              '${fx.quality.shortLabel} · Effect: ${fx.effectStatusLabel}',
          parent: 'Audio, Playback & Storage',
          keywords: 'audio stream quality',
          svgAsset: kSettingsAudioQualityIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(const _SettingsAudioQualityPage()),
        ),
        (
          id: 'section_playback',
          title: 'Playback & Transitions',
          subtitle: playbackSummary.isEmpty
              ? 'Gapless, crossfade, ReplayGain & video mode'
              : playbackSummary,
          parent: 'Audio, Playback & Storage',
          keywords: 'playback transitions',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(const _SettingsPlaybackPage()),
        ),
        (
          id: 'section_sounds_motion',
          title: 'Sounds & Motion',
          subtitle: soundsSummary,
          parent: 'Audio, Playback & Storage',
          keywords: 'sounds motion accessibility',
          svgAsset: kSettingsSoundsMotionIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(const _SettingsSoundsMotionPage()),
        ),
        (
          id: 'section_storage',
          title: 'Storage, Offline & Backup',
          subtitle:
              '${settings.offlineMode ? 'Offline Only' : 'Online'} · ${settings.cellularDataSaver ? 'Data Saver' : 'Full Quality'}',
          parent: 'Audio, Playback & Storage',
          keywords: 'storage offline backup',
          svgAsset: kSettingsStorageIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(const _SettingsStoragePage()),
        ),

        // --- Playback & Transitions inner features ---
        (
          id: 'feature_car_dap_mode',
          title: 'Car / DAP Mode',
          subtitle:
              'Playback & Transitions · ${settings.carDapMode ? 'Active' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'car dap mount oversized large high contrast transport controls touch targets',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.carDapMode ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'feature_car_dap_mode'),
          ),
        ),
        (
          id: 'feature_video_mode',
          title: 'Video Mode',
          subtitle:
              'Playback & Transitions · ${settings.videoModeEnabled ? 'On' : 'Audio-only'}',
          parent: 'Playback & Transitions',
          keywords: 'song video switch music video youtube yt music player',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.videoModeEnabled ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'feature_video_mode'),
          ),
        ),
        (
          id: 'feature_gapless',
          title: 'Gapless Queue Transitions',
          subtitle:
              'Playback & Transitions · ${settings.gaplessPlayback ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'gapless continuous flow queue transitions seamless playback',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.gaplessPlayback ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'feature_gapless'),
          ),
        ),
        (
          id: 'feature_automix',
          title: 'Automix DJ Transitions',
          subtitle:
              'Playback & Transitions · ${settings.automixEnabled ? 'Smart overlap active' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'automix dj transitions blend outro overlap equal power mix smart beat bpm mixing style club smooth extended radio',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.automixEnabled ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'feature_automix'),
          ),
        ),
        (
          id: 'feature_crossfade',
          title: 'Crossfade Duration',
          subtitle:
              'Playback & Transitions · ${settings.crossfadeSeconds == 0 ? 'OFF' : '${settings.crossfadeSeconds}s'}',
          parent: 'Playback & Transitions',
          keywords: 'crossfade duration seconds equal power fade blend tracks 2s 4s 6s 8s 12s',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.crossfadeSeconds > 0
              ? '${settings.crossfadeSeconds}s'
              : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'feature_crossfade'),
          ),
        ),
        (
          id: 'feature_replaygain',
          title: 'ReplayGain Loudness Normalization',
          subtitle:
              'Playback & Transitions · ${settings.replayGainMode.label}',
          parent: 'Playback & Transitions',
          keywords: 'replaygain loudness normalization volume track album gain',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.replayGainMode != ReplayGainMode.off
              ? settings.replayGainMode.label.toUpperCase()
              : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'feature_replaygain'),
          ),
        ),
        (
          id: 'feature_replaygain_preamp',
          title: 'Preamp Gain',
          subtitle:
              'Playback & Transitions · ${settings.replayGainPreampDb >= 0 ? '+' : ''}${settings.replayGainPreampDb.toStringAsFixed(1)} dB',
          parent: 'Playback & Transitions',
          keywords: 'preamp gain db replaygain boost loudness slider',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(
              highlightId: 'feature_replaygain_preamp',
            ),
          ),
        ),
        (
          id: 'feature_fixed_usb_vol_guard',
          title: 'Confirm Before Fixed USB Vol',
          subtitle:
              'Audio Quality · ${settings.fixedUsbVolGuardEnabled ? 'Warning dialog enabled' : 'Disabled'}',
          parent: 'Audio Quality',
          keywords:
              'fixed usb vol volume protection guard safety warning loud speaker w-king 100% full scale 0 dbfs',
          svgAsset: kSettingsAudioQualityIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.fixedUsbVolGuardEnabled ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsAudioQualityPage(
              highlightId: 'feature_fixed_usb_vol_guard',
            ),
          ),
        ),
        (
          id: 'feature_fixed_usb_vol_auto_pause',
          title: 'Auto-Pause on Fixed USB Vol',
          subtitle:
              'Audio Quality · ${settings.fixedUsbVolAutoPause ? 'Pauses playback first' : 'Disabled'}',
          parent: 'Audio Quality',
          keywords:
              'fixed usb vol auto pause volume protection safety loud speaker',
          svgAsset: kSettingsAudioQualityIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.fixedUsbVolAutoPause ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsAudioQualityPage(
              highlightId: 'feature_fixed_usb_vol_auto_pause',
            ),
          ),
        ),
        (
          id: 'feature_fixed_usb_vol_lock',
          title: 'Lock Fixed USB Vol Off',
          subtitle:
              'Audio Quality · ${settings.fixedUsbVolLock ? 'Blocked until unlocked' : 'Unlocked'}',
          parent: 'Audio Quality',
          keywords:
              'fixed usb vol lock disable block protection speaker safety 100%',
          svgAsset: kSettingsAudioQualityIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.fixedUsbVolLock ? 'LOCKED' : null,
          onTap: () => openSection(
            const _SettingsAudioQualityPage(
              highlightId: 'feature_fixed_usb_vol_lock',
            ),
          ),
        ),
        (
          id: 'feature_replaygain_clipping',
          title: 'Prevent Clipping Limiter',
          subtitle:
              'Playback & Transitions · ${settings.replayGainPreventClipping ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'prevent clipping limiter distortion peak tags replaygain',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.replayGainMode != ReplayGainMode.off &&
                  settings.replayGainPreventClipping
              ? 'ON'
              : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(
              highlightId: 'feature_replaygain_clipping',
            ),
          ),
        ),

        // --- Audio & Stream Quality inner features ---
        (
          id: 'feature_streaming_codec',
          title: 'Preferred streaming codec',
          subtitle: 'Audio & Stream Quality · ${fx.quality.displayName}',
          parent: 'Audio & Stream Quality',
          keywords: 'codec bitrate quality auto hires lossless flac 320k opus aac high medium low data saver providers',
          svgAsset: kSettingsAudioQualityIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: fx.quality.shortLabel,
          onTap: () => openSection(
            const _SettingsAudioQualityPage(
              highlightId: 'feature_streaming_codec',
            ),
          ),
        ),
        (
          id: 'feature_reset_fx',
          title: 'Active Effect & Reset to Normal',
          subtitle:
              'Audio & Stream Quality · Effect: ${fx.effectStatusLabel}',
          parent: 'Audio & Stream Quality',
          keywords: 'reset audio effect normal macro original dolby atmos resonance dirac dts meridian eq dsp',
          svgAsset: kSettingsAudioQualityIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: null,
          onTap: () => openSection(
            const _SettingsAudioQualityPage(highlightId: 'feature_reset_fx'),
          ),
        ),

        // --- Color Scheme & OLED inner features ---
        if (!appleX)
          (
            id: 'feature_color_palette',
            title: 'Color Palette',
            subtitle: 'Color Scheme & OLED · ${settings.colorScheme.label}',
            parent: 'Color Scheme & OLED',
            keywords: 'accent color palette sunset peach orchid lilac emerald violet',
            svgAsset: kSettingsColorSchemeIconAsset,
            outlineIcon: true,
            isSection: false,
            badge: null,
            onTap: () => openSection(
              const _SettingsColorSchemePage(
                highlightId: 'feature_color_palette',
              ),
            ),
          ),
        if (!appleX)
          (
            id: 'feature_minimal_color',
            title: 'Minimal Color',
            subtitle:
                'Color Scheme & OLED · ${settings.minimalColorScheme ? 'Minimal active' : 'Off'}',
            parent: 'Color Scheme & OLED',
            keywords: 'minimal monochrome dark white accent replace',
            svgAsset: kSettingsColorSchemeIconAsset,
            outlineIcon: true,
            isSection: false,
            badge: settings.minimalColorScheme ? 'ON' : null,
            onTap: () => openSection(
              const _SettingsColorSchemePage(
                highlightId: 'feature_minimal_color',
              ),
            ),
          ),

        // --- Sounds & Motion inner features ---
        (
          id: 'feature_sounds',
          title: 'Sounds',
          subtitle:
              'Sounds & Motion · ${settings.soundsEnabled ? 'Tactile icon sounds on' : 'Muted'}',
          parent: 'Sounds & Motion',
          keywords: 'sounds click icon tactile audio muted',
          svgAsset: kSettingsSoundsMotionIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.soundsEnabled ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsSoundsMotionPage(highlightId: 'feature_sounds'),
          ),
        ),
        (
          id: 'feature_haptics',
          title: 'Haptic Feedback',
          subtitle:
              'Sounds & Motion · ${settings.hapticsEnabled ? 'On' : 'Off'}',
          parent: 'Sounds & Motion',
          keywords: 'haptic feedback vibration tactile clicks controls',
          svgAsset: kSettingsSoundsMotionIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.hapticsEnabled ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsSoundsMotionPage(highlightId: 'feature_haptics'),
          ),
        ),
        (
          id: 'feature_reduce_motion',
          title: 'Reduce Motions',
          subtitle:
              'Sounds & Motion · ${settings.reduceMotion ? 'Animations off' : 'Spring animations on'}',
          parent: 'Sounds & Motion',
          keywords: 'reduce motion animation accessibility spring',
          svgAsset: kSettingsSoundsMotionIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.reduceMotion ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsSoundsMotionPage(
              highlightId: 'feature_reduce_motion',
            ),
          ),
        ),
        (
          id: 'feature_disable_splash_animation',
          title: 'Disable splash animation',
          subtitle:
              'Sounds & Motion · ${settings.disableSplashAnimation ? 'Opens straight to Home' : 'Plays on launch'}',
          parent: 'Sounds & Motion',
          keywords: 'splash screen intro startup launch animation skip disable',
          svgAsset: kSettingsSoundsMotionIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.disableSplashAnimation ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsSoundsMotionPage(
              highlightId: 'feature_disable_splash_animation',
            ),
          ),
        ),
        (
          id: 'feature_genre_cards',
          title: 'Search Genre Cards',
          subtitle:
              'Miscellaneous · ${settings.searchGenreShowcaseEnabled ? 'Visible' : 'Hidden'}',
          parent: 'Miscellaneous',
          keywords: 'search genre cards illustrations idle screen showcase',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.searchGenreShowcaseEnabled ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'feature_genre_cards'),
          ),
        ),
        (
          id: 'feature_library_moods_genres',
          title: 'Moods & Genres in Library',
          subtitle:
              'Miscellaneous · ${settings.libraryShowMoodsGenres ? 'Visible' : 'Hidden'}',
          parent: 'Miscellaneous',
          keywords: 'library moods genres cards bento filter hide show',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.libraryShowMoodsGenres ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(
              highlightId: 'feature_library_moods_genres',
            ),
          ),
        ),

        // --- Storage, Offline & Backup inner features ---
        (
          id: 'feature_offline_mode',
          title: 'Offline Mode',
          subtitle:
              'Storage, Offline & Backup · ${settings.offlineMode ? 'Local only' : 'Online'}',
          parent: 'Storage, Offline & Backup',
          keywords: 'offline mode local music only standalone disable online search',
          svgAsset: kSettingsStorageIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.offlineMode ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsStoragePage(highlightId: 'feature_offline_mode'),
          ),
        ),
        (
          id: 'feature_hires_backup_tools',
          title: 'Hi-Res & Local Backup Tools',
          subtitle:
              'Storage, Offline & Backup · .m3u8, .pls & SHA-256 JSON backup',
          parent: 'Storage, Offline & Backup',
          keywords: 'hi-res hires backup tools import export m3u8 pls playlist json sha-256',
          svgAsset: kSettingsStorageIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: null,
          onTap: () => openSection(
            const _SettingsStoragePage(
              highlightId: 'feature_hires_backup_tools',
            ),
          ),
        ),
        (
          id: 'feature_data_saver',
          title: 'Cellular Data Saver',
          subtitle:
              'Storage, Offline & Backup · ${settings.cellularDataSaver ? 'On' : 'Off'}',
          parent: 'Storage, Offline & Backup',
          keywords: 'cellular data saver mobile opus compact bitrates',
          svgAsset: kSettingsStorageIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.cellularDataSaver ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsStoragePage(highlightId: 'feature_data_saver'),
          ),
        ),
        (
          id: 'feature_auto_cache_covers',
          title: 'Auto-Cache Private Covers',
          subtitle:
              'Storage, Offline & Backup · ${settings.autoCacheCovers ? 'On' : 'Off'}',
          parent: 'Storage, Offline & Backup',
          keywords: 'auto cache private covers artwork local track storage',
          svgAsset: kSettingsStorageIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.autoCacheCovers ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsStoragePage(
              highlightId: 'feature_auto_cache_covers',
            ),
          ),
        ),
        (
          id: 'feature_download_location',
          title: 'Download Location',
          subtitle: 'Storage, Offline & Backup · App Default or custom folder',
          parent: 'Storage, Offline & Backup',
          keywords:
              'download location folder path directory storage sd card custom music offline',
          svgAsset: kSettingsStorageIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: null,
          onTap: () => openSection(
            const _SettingsStoragePage(
              highlightId: 'feature_download_location',
            ),
          ),
        ),

        // --- Selector sub-options ---
        (
          id: 'feature_boombox',
          title: 'BoomBox Mode',
          subtitle: 'Make mixtapes and customize your cassette player',
          parent: 'Settings',
          keywords: 'boom box boombox mode cassette special player stereo bass spectrum mixtapes tapes garage',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: null,
          onTap: () => BoomBoxMode.open(context),
        ),
        (
          id: 'feature_player_styles',
          title: 'Classic · Immersive · Vinyl · Horizon · Stack · Luma',
          subtitle: 'Music Player Appearance · Now Playing layouts',
          parent: 'Music Player Appearance',
          keywords: 'classic immersive vinyl deck rpm tonearm silver s-arm carbon blade gold j-arm horizon stack card stack luma aura now playing',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: null,
          onTap: () => openSection(playerAppearancePage(highlight: true)),
        ),
        if (!appleX)
          (
            id: 'feature_nav_styles',
            title: 'Floating Pill & Glass Surface',
            subtitle: 'Navigation Menu · Dock, Pill, Clear, Soft Mist, Liquid, Frosted, Prism',
            parent: 'Navigation Menu',
            keywords: 'classic dock floating pill ios emerald plain clear soft mist liquid frosted prism glass surface',
            svgAsset: kSettingsNavigationMenuIconAsset,
            outlineIcon: true,
            isSection: false,
            badge: null,
            onTap: () => openSection(navigationMenuPage(highlight: true)),
          ),
        (
          id: 'feature_font_families',
          title: 'Urbanist · Bricolage Grotesque · Plus Jakarta Sans',
          subtitle: 'App Font · ${settings.fontFamily.label}',
          parent: 'App Font',
          keywords: 'urbanist bricolage grotesque plus jakarta sans typography font',
          svgAsset: kSettingsAppFontIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: null,
          onTap: () => openSection(appFontPage(highlight: true)),
        ),
        if (!appleX)
          (
            id: 'feature_screen_sizes',
            title: '75% · 100% · 125% Display Scale',
            subtitle: 'Screen Size · ${settings.screenSize.label}',
            parent: 'Screen Size',
            keywords: '75% 100% 125% screen size dpi zoom compact wider larger accessibility eye',
            svgAsset: kSettingsAppFontIconAsset,
            outlineIcon: true,
            isSection: false,
            badge: null,
            onTap: () => openSection(screenSizePage(highlight: true)),
          ),
        if (!appleX)
          (
            id: 'feature_icon_families',
            title: 'Aether · Groove · Classic · Studio · Lumino · Chroma · Prism · Frosted',
            subtitle: 'UI Icons · ${settings.iconFamily.label}',
            parent: 'UI Icons',
            keywords: 'aether groove classic studio lumino chroma prism frosted icon pack style',
            svgAsset: kSettingsUiIconsIconAsset,
            outlineIcon: true,
            isSection: false,
            badge: null,
            onTap: () => openSection(uiIconsPage(highlight: true)),
          ),

        // --- Miscellaneous section & 11 live-wired toggles ---
        (
          id: 'section_misc',
          title: 'Miscellaneous',
          subtitle:
              'Display, search, lyrics, privacy & diagnostics',
          parent: 'Miscellaneous',
          keywords: 'miscellaneous misc extra options toggles tweaks advanced',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(const _SettingsMiscPage()),
        ),
        (
          id: 'misc_keep_screen_on',
          title: 'Keep Screen Awake',
          subtitle:
              'Miscellaneous · ${settings.miscKeepScreenOn ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'keep screen awake stay on display dim timeout now playing',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscKeepScreenOn ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_keep_screen_on'),
          ),
        ),
        (
          id: 'misc_hide_status_bar',
          title: 'Hide Status Bar',
          subtitle:
              'Miscellaneous · ${settings.miscHideStatusBar ? 'Immersive' : 'Visible'}',
          parent: 'Miscellaneous',
          keywords: 'hide status bar notification bar center clock battery fullscreen immersive mode',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscHideStatusBar ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_hide_status_bar'),
          ),
        ),
        (
          id: 'misc_show_audio_format_badges',
          title: 'Show Format & Bitrate Badges',
          subtitle:
              'Miscellaneous · ${settings.miscShowAudioFormatBadges ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'format bitrate badge flac hi-res opus pill quality display',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscShowAudioFormatBadges ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(
              highlightId: 'misc_show_audio_format_badges',
            ),
          ),
        ),
        (
          id: 'misc_hide_home_track_indicators',
          title: 'Hide Home Track Indicators',
          subtitle:
              'Miscellaneous · ${settings.miscHideHomeTrackIndicators ? 'Hidden' : 'Visible'}',
          parent: 'Miscellaneous',
          keywords: 'home track indicators badges lossless stream cloud hide',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscHideHomeTrackIndicators ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(
              highlightId: 'misc_hide_home_track_indicators',
            ),
          ),
        ),
        (
          id: 'misc_compact_track_rows',
          title: 'Compact Track Rows',
          subtitle:
              'Miscellaneous · ${settings.miscCompactTrackRows ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'compact track rows dense list spacing small height',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscCompactTrackRows ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_compact_track_rows'),
          ),
        ),
        (
          id: 'misc_auto_play_next',
          title: 'Autoplay Similar Tracks',
          subtitle:
              'Playback & Transitions · ${settings.miscAutoPlayNext ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'autoplay similar related radio continue queue ends',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscAutoPlayNext ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'misc_auto_play_next'),
          ),
        ),
        (
          id: 'misc_auto_open_player',
          title: 'Auto-Open Player on Play',
          subtitle:
              'Playback & Transitions · ${settings.miscAutoOpenPlayer ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'auto open player view full screen playing track click mini player',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscAutoOpenPlayer ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'misc_auto_open_player'),
          ),
        ),
        (
          id: 'misc_open_on_lyrics_tab',
          title: 'Open Player on Lyrics',
          subtitle:
              'Playback & Transitions · ${settings.miscOpenOnLyricsTab ? 'Lyrics first' : 'Cover first'}',
          parent: 'Playback & Transitions',
          keywords: 'open player lyrics tab first default mini player',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscOpenOnLyricsTab ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'misc_open_on_lyrics_tab'),
          ),
        ),
        (
          id: 'misc_pause_on_mute',
          title: 'Pause When Muted',
          subtitle:
              'Playback & Transitions · ${settings.miscPauseOnMute ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'pause mute volume zero silent stop playback',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscPauseOnMute ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'misc_pause_on_mute'),
          ),
        ),
        (
          id: 'misc_auto_shuffle_queue',
          title: 'Auto-Shuffle New Queues',
          subtitle:
              'Playback & Transitions · ${settings.miscAutoShuffleQueue ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'auto shuffle queue random order playlist album',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscAutoShuffleQueue ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'misc_auto_shuffle_queue'),
          ),
        ),
        (
          id: 'misc_skip_short_tracks',
          title: 'Skip Short Audio Clips',
          subtitle:
              'Miscellaneous · ${settings.miscSkipShortTracks ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'skip short audio clips 30s skits intros teasers search filter',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscSkipShortTracks ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_skip_short_tracks'),
          ),
        ),
        (
          id: 'misc_pause_on_headset_disconnect',
          title: 'Pause on Audio Disconnect',
          subtitle:
              'Playback & Transitions · ${settings.miscPauseOnHeadsetDisconnect ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'pause disconnect headphones bluetooth headset audio output',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscPauseOnHeadsetDisconnect ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(
              highlightId: 'misc_pause_on_headset_disconnect',
            ),
          ),
        ),
        (
          id: 'misc_save_search_history',
          title: 'Save Search History',
          subtitle:
              'Miscellaneous · ${settings.miscSaveSearchHistory ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'save search history recent queries privacy',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscSaveSearchHistory ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_save_search_history'),
          ),
        ),
        (
          id: 'misc_auto_match_lyrics',
          title: 'Auto-Fetch Synced Lyrics',
          subtitle:
              'Miscellaneous · ${settings.miscAutoMatchLyrics ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'auto fetch match synced lyrics lrc time',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscAutoMatchLyrics ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_auto_match_lyrics'),
          ),
        ),
        (
          id: 'misc_include_live_tracks',
          title: 'Include Live Performances',
          subtitle:
              'Miscellaneous · ${settings.miscIncludeLiveTracks ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'include live performances concert uploads search filter',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscIncludeLiveTracks ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_include_live_tracks'),
          ),
        ),
        (
          id: 'misc_hide_duplicate_tracks',
          title: 'Hide Duplicate Tracks',
          subtitle:
              'Miscellaneous · ${settings.miscHideDuplicateTracks ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'hide duplicate deduplicate identical songs playlists search',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscHideDuplicateTracks ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_hide_duplicate_tracks'),
          ),
        ),
        (
          id: 'misc_share_listening_stats',
          title: 'Track Listening Stats',
          subtitle:
              'Miscellaneous · ${settings.miscShareListeningStats ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'track listening stats history play count insights privacy',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscShareListeningStats ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_share_listening_stats'),
          ),
        ),
        (
          id: 'misc_show_crash_diagnostics',
          title: 'Verbose Debug Diagnostics',
          subtitle:
              'Miscellaneous · ${settings.miscShowCrashDiagnostics ? 'On' : 'Off'}',
          parent: 'Miscellaneous',
          keywords: 'verbose debug diagnostics crash logs troubleshooting developer',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miscShowCrashDiagnostics ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_show_crash_diagnostics'),
          ),
        ),

        // --- Player, Gestures & Lyrics ---
        (
          id: 'section_player_experience',
          title: 'Player, Gestures & Lyrics',
          subtitle:
              '${settings.playerShowTotalDuration ? 'Total Duration' : 'Time Remaining'} · Double-Tap ${settings.playerDoubleTapAction.shortLabel} · Lyrics ${(settings.lyricsFontScale * 100).round()}%',
          parent: 'Audio, Playback & Storage',
          keywords:
              'player duration remaining gestures double tap swipe mini player lyrics font size alignment romanize',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: null,
          onTap: () => openSection(const _SettingsPlayerExperiencePage()),
        ),
        (
          id: 'player_show_total_duration',
          title: 'Show Total Duration in Player',
          subtitle:
              'Player, Gestures & Lyrics · ${settings.playerShowTotalDuration ? 'Total length' : 'Time remaining'}',
          parent: 'Player, Gestures & Lyrics',
          keywords:
              'total duration music length time remaining countdown timestamp clock timer player scrubber',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.playerShowTotalDuration ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'player_show_total_duration',
            ),
          ),
        ),
        if (settings.playerAppearance == MusicPlayerAppearance.classic &&
            settings.classicPlayerStyle == ClassicPlayerStyle.defaultStyle)
          (
            id: 'classic_show_ncs_visualizer',
          title: 'NCS Visualizer Button (Classic · Default)',
          subtitle:
              'Music Player Appearance · ${settings.classicShowNcsVisualizer ? 'Shown' : 'Hidden'}',
          parent: 'Music Player Appearance',
          keywords:
              'ncs visualizer button classic player show hide stage icon toggle',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.classicShowNcsVisualizer ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'classic_show_ncs_visualizer',
            ),
          ),
        ),
        (
          id: 'player_double_tap_action',
          title: 'Double-Tap Cover Action',
          subtitle:
              'Player, Gestures & Lyrics · ${settings.playerDoubleTapAction.label}',
          parent: 'Player, Gestures & Lyrics',
          keywords:
              'double tap cover artwork gesture like seek play pause skip forward rewind',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.playerDoubleTapAction.shortLabel.toUpperCase(),
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'player_double_tap_action',
            ),
          ),
        ),
        (
          id: 'player_swipe_artwork_skip',
          title: 'Swipe Cover to Skip',
          subtitle:
              'Player, Gestures & Lyrics · ${settings.playerSwipeArtworkToSkip ? 'On' : 'Off'}',
          parent: 'Player, Gestures & Lyrics',
          keywords: 'swipe artwork cover gesture skip next previous track',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.playerSwipeArtworkToSkip ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'player_swipe_artwork_skip',
            ),
          ),
        ),
        (
          id: 'mini_player_swipe_skip',
          title: 'Mini-Player Swipe to Skip',
          subtitle:
              'Player, Gestures & Lyrics · ${settings.miniPlayerSwipeToSkip ? 'On' : 'Off'}',
          parent: 'Player, Gestures & Lyrics',
          keywords: 'mini player swipe horizontal gesture skip track lock',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miniPlayerSwipeToSkip ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'mini_player_swipe_skip',
            ),
          ),
        ),
        (
          id: 'mini_player_show_progress',
          title: 'Mini-Player Progress Bar',
          subtitle:
              'Player, Gestures & Lyrics · ${settings.miniPlayerShowProgress ? 'Shown' : 'Hidden'}',
          parent: 'Player, Gestures & Lyrics',
          keywords: 'mini player progress bar filament line bottom',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.miniPlayerShowProgress ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'mini_player_show_progress',
            ),
          ),
        ),
        (
          id: 'lyrics_font_scale',
          title: 'Lyrics Text Size',
          subtitle:
              'Player, Gestures & Lyrics · ${(settings.lyricsFontScale * 100).round()}%',
          parent: 'Player, Gestures & Lyrics',
          keywords: 'lyrics font size scale larger smaller reader karaoke text',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: '${(settings.lyricsFontScale * 100).round()}%',
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'lyrics_font_scale',
            ),
          ),
        ),
        (
          id: 'lyrics_alignment',
          title: 'Lyrics Alignment',
          subtitle:
              'Player, Gestures & Lyrics · ${settings.lyricsAlignment.label}',
          parent: 'Player, Gestures & Lyrics',
          keywords: 'lyrics alignment left center right justify karaoke',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.lyricsAlignment.label.toUpperCase(),
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'lyrics_alignment',
            ),
          ),
        ),
        (
          id: 'lyrics_romanize',
          title: 'Auto-Romanize Lyrics',
          subtitle:
              'Player, Gestures & Lyrics · ${ref.watch(lyricsRomanizeProvider) ? 'On' : 'Off'}',
          parent: 'Player, Gestures & Lyrics',
          keywords:
              'romanize romaji pinyin pronunciation transliteration japanese korean chinese lyrics',
          svgAsset: kSettingsPlayerAppearanceIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: ref.watch(lyricsRomanizeProvider) ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlayerExperiencePage(
              highlightId: 'lyrics_romanize',
            ),
          ),
        ),
        (
          id: 'feature_seek_step',
          title: 'Seek Step Interval',
          subtitle: 'Playback & Transitions · ${settings.seekStepSeconds}s',
          parent: 'Playback & Transitions',
          keywords:
              'seek step interval jump forward rewind skip seconds 5s 10s 15s 30s',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: '${settings.seekStepSeconds}s',
          onTap: () => openSection(
            const _SettingsPlaybackPage(highlightId: 'feature_seek_step'),
          ),
        ),
        (
          id: 'feature_skip_previous_threshold',
          title: 'Previous Button Restart Threshold',
          subtitle: settings.skipPreviousRestartSeconds == 0
              ? 'Playback & Transitions · Always previous track'
              : 'Playback & Transitions · Restart after ${settings.skipPreviousRestartSeconds}s',
          parent: 'Playback & Transitions',
          keywords:
              'previous button restart threshold back track skip behavior seconds',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.skipPreviousRestartSeconds == 0
              ? 'OFF'
              : '${settings.skipPreviousRestartSeconds}s',
          onTap: () => openSection(
            const _SettingsPlaybackPage(
              highlightId: 'feature_skip_previous_threshold',
            ),
          ),
        ),
        (
          id: 'feature_smooth_play_pause_fade',
          title: 'Smooth Play / Pause Fade',
          subtitle:
              'Playback & Transitions · ${settings.smoothPlayPauseFade ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'smooth fade play pause ramp volume soft clickless',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.smoothPlayPauseFade ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(
              highlightId: 'feature_smooth_play_pause_fade',
            ),
          ),
        ),
        (
          id: 'feature_sleep_timer_fade_out',
          title: 'Sleep Timer Gentle Fade-Out',
          subtitle:
              'Playback & Transitions · ${settings.sleepTimerFadeOut ? 'On' : 'Off'}',
          parent: 'Playback & Transitions',
          keywords: 'sleep timer fade out volume gentle bedtime night',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.sleepTimerFadeOut ? 'ON' : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(
              highlightId: 'feature_sleep_timer_fade_out',
            ),
          ),
        ),
        (
          id: 'feature_max_volume_limiter',
          title: 'Safe Hearing Volume Limiter',
          subtitle: settings.maxVolumePercent < 100
              ? 'Playback & Transitions · Capped at ${settings.maxVolumePercent}%'
              : 'Playback & Transitions · Off (Full range)',
          parent: 'Playback & Transitions',
          keywords:
              'safe hearing volume limiter cap protection ears loud iem guard',
          svgAsset: kSettingsPlaybackIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: settings.maxVolumePercent < 100
              ? '${settings.maxVolumePercent}%'
              : null,
          onTap: () => openSection(
            const _SettingsPlaybackPage(
              highlightId: 'feature_max_volume_limiter',
            ),
          ),
        ),
        (
          id: 'misc_startup_tab',
          title: 'Default Launch Tab',
          subtitle:
              'Miscellaneous · ${const ['Home', 'Explore', 'Radio', 'Library'][settings.startupTabIndex.clamp(0, 3)]}',
          parent: 'Miscellaneous',
          keywords: 'default launch startup tab screen home explore radio library',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: const ['HOME', 'EXPLORE', 'RADIO', 'LIBRARY']
              [settings.startupTabIndex.clamp(0, 3)],
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_startup_tab'),
          ),
        ),
        (
          id: 'misc_reset_defaults',
          title: 'Reset Settings to Defaults',
          subtitle: 'Miscellaneous · Restore factory preferences',
          parent: 'Miscellaneous',
          keywords: 'reset restore factory defaults clear preferences settings',
          svgAsset: kSettingsMiscIconAsset,
          outlineIcon: true,
          isSection: false,
          badge: null,
          onTap: () => openSection(
            const _SettingsMiscPage(highlightId: 'misc_reset_defaults'),
          ),
        ),

        // --- Integrations & Widget ---
        (
          id: 'integration_lastfm',
          title: 'Last.fm Scrobbling',
          subtitle: lastFmSubtitle,
          parent: 'Integrations & Widget',
          keywords: 'lastfm last.fm scrobble tracking history',
          svgAsset: kIntegrationLastFmIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: integrations.isLastFmActive ? 'ON' : null,
          onTap: () {
            JiggFeedback.playTap(ref);
            _searchFocusNode.unfocus();
            LastFmSetupSheet.show(context);
          },
        ),
        (
          id: 'integration_listenbrainz',
          title: 'ListenBrainz',
          subtitle: listenBrainzSubtitle,
          parent: 'Integrations & Widget',
          keywords: 'listenbrainz scrobble open source token listens',
          svgAsset: kIntegrationListenBrainzIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: integrations.isListenBrainzActive ? 'ON' : null,
          onTap: () {
            JiggFeedback.playTap(ref);
            _searchFocusNode.unfocus();
            ListenBrainzSetupSheet.show(context);
          },
        ),
        (
          id: 'integration_discord',
          title: 'Discord Rich Presence',
          subtitle: discordSubtitle,
          parent: 'Integrations & Widget',
          keywords: 'discord rpc rich presence status gateway listening',
          svgAsset: kIntegrationDiscordIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: integrations.discordStatus == DiscordRpcStatus.connected
              ? 'LIVE'
              : null,
          onTap: () {
            JiggFeedback.playTap(ref);
            _searchFocusNode.unfocus();
            DiscordRpcSetupSheet.show(context);
          },
        ),
        (
          id: 'integration_home_widget',
          title: 'Home-Screen Music Widget',
          subtitle: widgetSubtitle,
          parent: 'Integrations & Widget',
          keywords: 'home screen widget android pin artwork controls',
          svgAsset: kIntegrationHomeWidgetIconAsset,
          outlineIcon: true,
          isSection: true,
          badge: integrations.activeHomeWidgetCount > 0
              ? '${integrations.activeHomeWidgetCount}'
              : null,
          onTap: () {
            JiggFeedback.playTap(ref);
            _searchFocusNode.unfocus();
            HomeWidgetSetupSheet.show(context);
          },
        ),
      ];

      final scored = index
          .map((item) => (
                item: item,
                score: _searchScore(
                  normalizedQuery,
                  title: item.title,
                  subtitle: item.subtitle,
                  parent: item.parent,
                  keywords: item.keywords,
                ),
              ),)
          .where((e) => e.score != null)
          .toList()
        ..sort((a, b) {
          final byScore = a.score!.compareTo(b.score!);
          if (byScore != 0) return byScore;
          if (a.item.isSection != b.item.isSection) {
            return a.item.isSection ? 1 : -1;
          }
          return a.item.title.compareTo(b.item.title);
        });

      final showThemeSection = _searchScore(
            normalizedQuery,
            title: 'Theme Mode',
            subtitle: 'Dark Obsidian Light Paper System Auto',
            parent: 'Appearance & Theme',
            keywords: 'theme dark light system auto obsidian paper mode',
          ) !=
          null;

      hasResults = showThemeSection || scored.isNotEmpty;

      if (showThemeSection) {
        listChildren.addAll([
          const _SectionLabel('APPEARANCE & THEME'),
          const SizedBox(height: 8),
          const ThemeModeSelector(compact: true),
        ]);
      }

      if (scored.isNotEmpty) {
        if (listChildren.isNotEmpty) {
          listChildren.add(const SizedBox(height: 18));
        }
        listChildren.addAll([
          const _SectionLabel(
            'RESULTS',
          ),
          const SizedBox(height: 8),
          _MenuGroupCard(
            dividerIndent: 52,
            children: scored
                .map(
                  (e) => _IntegrationNavRow(
                    key: Key('settings_search_result_${e.item.id}'),
                    svgAsset: e.item.svgAsset,
                    outlineIcon: e.item.outlineIcon,
                    title: e.item.title,
                    subtitle: e.item.subtitle,
                    badge: e.item.badge,
                    onTap: e.item.onTap,
                  ),
                )
                .toList(),
          ),
        ]);
      }
    }

    final showCancel = _searchFocusNode.hasFocus || _query.isNotEmpty;
    final animDuration =
        settings.reduceMotion ? Duration.zero : const Duration(milliseconds: 200);
    return Scaffold(
      key: const Key('app_settings_sheet'),
      backgroundColor: _settingsCanvasBg(context),
      body: SafeArea(
        child: Column(
          children: [
            _FullScreenMenuHeader(
              title: 'App Settings',
              closeLabel: 'Close app settings',
              onClose: () {
                JiggFeedback.playTap(ref);
                ProfileMenuSheet._safePop(context);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
              child: Row(
                children: [
                  Expanded(
                    child: SettingsSearchBar.field(
                      key: const Key('app_settings_search_bar'),
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      autofocus: widget.focusSearch,
                    ),
                  ),
                  AnimatedSize(
                    duration: animDuration,
                    curve: Curves.easeOutCubic,
                    child: showCancel
                        ? Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: Semantics(
                              button: true,
                              label: 'Cancel search',
                              child: GestureDetector(
                                key: const Key('app_settings_search_cancel_btn'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  JiggFeedback.playTap(ref);
                                  _clearAndUnfocus();
                                },
                                child: SizedBox(
                                  height: 44,
                                  child: Center(
                                    child: Text(
                                      'Cancel',
                                      style: context.text.bodyMedium?.copyWith(
                                        color: tokens.ink,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: hasResults
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 36),
                      physics: SkiftScrollPhysics.sheet,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      children: listChildren,
                    )
                  : Center(
                      key: const Key('app_settings_search_empty'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TyfsIcon(
                              TyfsIconGlyph.search,
                              size: 32,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No Results',
                              style: context.text.titleMedium?.copyWith(
                                color: tokens.ink,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'No settings match "${_query.trim()}"',
                              textAlign: TextAlign.center,
                              style: context.text.bodySmall?.copyWith(
                                color: tokens.inkMuted,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ).withClassicArt(context),
    );
  }
}

/// Wraps a setting row or card and plays a smooth double-pulse highlight
/// indicator when redirected from App Settings search.
class _SettingsHighlightTarget extends ConsumerStatefulWidget {
  const _SettingsHighlightTarget({
    required this.active,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.targetId,
  });

  final bool active;
  final Widget child;
  final BorderRadius borderRadius;
  final String? targetId;

  @override
  ConsumerState<_SettingsHighlightTarget> createState() =>
      _SettingsHighlightTargetState();
}

class _SettingsHighlightTargetState
    extends ConsumerState<_SettingsHighlightTarget>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _pulse;
  Timer? _startTimer;

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      final reduceMotion = ref.read(appSettingsProvider).reduceMotion;
      final ctrl = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: reduceMotion ? 900 : 1650),
      );
      _controller = ctrl;
      _pulse = reduceMotion
          ? TweenSequence<double>([
              TweenSequenceItem(
                tween: Tween<double>(begin: 0.0, end: 1.0)
                    .chain(CurveTween(curve: Curves.easeOut)),
                weight: 22,
              ),
              TweenSequenceItem(
                tween: ConstantTween<double>(1.0),
                weight: 44,
              ),
              TweenSequenceItem(
                tween: Tween<double>(begin: 1.0, end: 0.0)
                    .chain(CurveTween(curve: Curves.easeIn)),
                weight: 34,
              ),
            ]).animate(ctrl)
          : TweenSequence<double>([
              TweenSequenceItem(
                tween: Tween<double>(begin: 0.0, end: 1.0)
                    .chain(CurveTween(curve: Curves.easeOutCubic)),
                weight: 16,
              ),
              TweenSequenceItem(
                tween: Tween<double>(begin: 1.0, end: 0.14)
                    .chain(CurveTween(curve: Curves.easeInOutCubic)),
                weight: 22,
              ),
              TweenSequenceItem(
                tween: Tween<double>(begin: 0.14, end: 0.88)
                    .chain(CurveTween(curve: Curves.easeInOutCubic)),
                weight: 22,
              ),
              TweenSequenceItem(
                tween: Tween<double>(begin: 0.88, end: 0.0)
                    .chain(CurveTween(curve: Curves.easeInCubic)),
                weight: 40,
              ),
            ]).animate(ctrl);

      _startTimer = Timer(
        Duration(milliseconds: reduceMotion ? 40 : 280),
        () {
          if (!mounted) return;
          Scrollable.ensureVisible(
            context,
            alignment: 0.3,
            duration: Duration(milliseconds: reduceMotion ? 0 : 280),
            curve: Curves.easeOutCubic,
          );
          ctrl.forward(from: 0.0);
        },
      );
    }
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pulse = _pulse;
    if (!widget.active || pulse == null) {
      return widget.child;
    }
    final tokens = context.tokens;
    return AnimatedBuilder(
      animation: pulse,
      builder: (context, child) {
        final t = pulse.value.clamp(0.0, 1.0);
        if (t <= 0.001) return child!;
        return DecoratedBox(
          key: Key('settings_highlight_active_${widget.targetId ?? 'target'}'),
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            color: tokens.accent.withValues(alpha: 0.16 * t),
            borderRadius: widget.borderRadius,
            border: Border.all(
              color: tokens.accent.withValues(alpha: 0.62 * t),
              width: 1.4,
            ),
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _SettingsMiscPage extends ConsumerWidget {
  const _SettingsMiscPage({this.highlightId});

  final String? highlightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);

    return Scaffold(
      key: const Key('settings_page_misc'),
      backgroundColor: _settingsCanvasBg(context),
      body: SafeArea(
        child: Column(
          children: [
            _FullScreenMenuHeader(
              title: 'Miscellaneous',
              closeLabel: 'Close miscellaneous settings',
              onClose: () {
                JiggFeedback.playTap(ref);
                ProfileMenuSheet._safePop(context);
              },
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 36),
                physics: SkiftScrollPhysics.sheet,
                children: [
                  const _SectionLabel('INTERFACE & DISPLAY'),
                  const SizedBox(height: 8),
                  _MenuGroupCard(
                    iconless: true,
                    children: [
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_keep_screen_on',
                        targetId: 'misc_keep_screen_on',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_keep_screen_on_toggle'),
                          title: 'Keep Screen Awake',
                          subtitle:
                              'Prevent display from dimming while Now Playing is open',
                          value: settings.miscKeepScreenOn,
                          onChanged: settingsCtrl.setMiscKeepScreenOn,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_hide_status_bar',
                        targetId: 'misc_hide_status_bar',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_hide_status_bar_toggle'),
                          title: 'Hide Status Bar',
                          subtitle:
                              'Use immersive fullscreen mode to hide the top status bar',
                          value: settings.miscHideStatusBar,
                          onChanged: settingsCtrl.setMiscHideStatusBar,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_show_audio_format_badges',
                        targetId: 'misc_show_audio_format_badges',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_format_badges_toggle'),
                          title: 'Show Format & Bitrate Badges',
                          subtitle:
                              'Show FLAC, Hi-Res, codec, and bitrate pills across players',
                          value: settings.miscShowAudioFormatBadges,
                          onChanged: settingsCtrl.setMiscShowAudioFormatBadges,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active:
                            highlightId == 'misc_hide_home_track_indicators',
                        targetId: 'misc_hide_home_track_indicators',
                        child: _SettingsToggleRow(
                          key: const Key(
                            'settings_misc_hide_home_indicators_toggle',
                          ),
                          title: 'Hide Home Track Indicators',
                          subtitle:
                              'Hide source & quality badges on Home track cards',
                          value: settings.miscHideHomeTrackIndicators,
                          onChanged:
                              settingsCtrl.setMiscHideHomeTrackIndicators,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_compact_track_rows',
                        targetId: 'misc_compact_track_rows',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_compact_rows_toggle'),
                          title: 'Compact Track Rows',
                          subtitle:
                              'Tighter list spacing in search results to fit more songs',
                          value: settings.miscCompactTrackRows,
                          onChanged: settingsCtrl.setMiscCompactTrackRows,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_startup_tab',
                        targetId: 'misc_startup_tab',
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Default Launch Tab',
                                      style: context.text.titleSmall?.copyWith(
                                        fontSize: tokens.isAppleX ? 16 : 15,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing:
                                            tokens.isAppleX ? -0.18 : -0.15,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    const ['HOME', 'EXPLORE', 'RADIO', 'LIBRARY']
                                        [settings.startupTabIndex.clamp(0, 3)],
                                    style: SkiftTheme.mono(
                                      color: tokens.accent,
                                      size: 10.5,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Choose which screen opens automatically when Skift starts',
                                style: context.text.bodySmall?.copyWith(
                                  color: tokens.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: const [
                                  (0, 'Home'),
                                  (1, 'Explore'),
                                  (2, 'Radio'),
                                  (3, 'Library'),
                                ].map((entry) {
                                  final (idx, label) = entry;
                                  final active =
                                      settings.startupTabIndex == idx;
                                  return Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      child: GestureDetector(
                                        key: Key('settings_startup_tab_$idx'),
                                        onTap: () {
                                          JiggFeedback.playTap(ref);
                                          settingsCtrl.setStartupTabIndex(idx);
                                        },
                                        child: Container(
                                          alignment: Alignment.center,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: active
                                                ? tokens.accent
                                                : tokens.surfaceHigh,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: active
                                                  ? tokens.accent
                                                  : tokens.border,
                                            ),
                                          ),
                                          child: Text(
                                            label,
                                            style: SkiftTheme.mono(
                                              color: active
                                                  ? tokens.onAccent
                                                  : tokens.ink,
                                              size: 10.5,
                                              weight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const _SectionLabel('SEARCH & LIBRARY'),
                  const SizedBox(height: 8),
                  _MenuGroupCard(
                    iconless: true,
                    children: [
                      _SettingsHighlightTarget(
                        active: highlightId == 'feature_genre_cards',
                        targetId: 'feature_genre_cards',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_genre_cards_toggle'),
                          title: 'Search Genre Cards',
                          subtitle: settings.searchGenreShowcaseEnabled
                              ? 'Show genre illustrations in Search'
                              : 'Hidden from Search idle screen',
                          value: settings.searchGenreShowcaseEnabled,
                          onChanged: settingsCtrl.setSearchGenreShowcaseEnabled,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'feature_library_moods_genres',
                        targetId: 'feature_library_moods_genres',
                        child: _SettingsToggleRow(
                          key: const Key(
                            'settings_misc_library_moods_genres_toggle',
                          ),
                          title: 'Moods & Genres in Library',
                          subtitle: settings.libraryShowMoodsGenres
                              ? 'Show Moods & Genres cards in Library'
                              : 'Hidden from Library screen',
                          value: settings.libraryShowMoodsGenres,
                          onChanged: settingsCtrl.setLibraryShowMoodsGenres,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_save_search_history',
                        targetId: 'misc_save_search_history',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_search_history_toggle'),
                          title: 'Save Search History',
                          subtitle:
                              'Keep recent queries locally for faster repeat searches',
                          value: settings.miscSaveSearchHistory,
                          onChanged: settingsCtrl.setMiscSaveSearchHistory,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_auto_match_lyrics',
                        targetId: 'misc_auto_match_lyrics',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_auto_lyrics_toggle'),
                          title: 'Auto-Fetch Synced Lyrics',
                          subtitle:
                              'Load time-synced lyrics automatically when tracks start',
                          value: settings.miscAutoMatchLyrics,
                          onChanged: settingsCtrl.setMiscAutoMatchLyrics,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_include_live_tracks',
                        targetId: 'misc_include_live_tracks',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_include_live_toggle'),
                          title: 'Include Live Performances',
                          subtitle:
                              'Show live versions and concert uploads in search results',
                          value: settings.miscIncludeLiveTracks,
                          onChanged: settingsCtrl.setMiscIncludeLiveTracks,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_hide_duplicate_tracks',
                        targetId: 'misc_hide_duplicate_tracks',
                        child: _SettingsToggleRow(
                          key: const Key(
                            'settings_misc_hide_duplicates_toggle',
                          ),
                          title: 'Hide Duplicate Tracks',
                          subtitle:
                              'Deduplicate identical songs inside search results',
                          value: settings.miscHideDuplicateTracks,
                          onChanged: settingsCtrl.setMiscHideDuplicateTracks,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_skip_short_tracks',
                        targetId: 'misc_skip_short_tracks',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_skip_short_toggle'),
                          title: 'Skip Short Audio Clips',
                          subtitle:
                              'Hide tracks under 30 seconds (skits & intros) in search',
                          value: settings.miscSkipShortTracks,
                          onChanged: settingsCtrl.setMiscSkipShortTracks,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const _SectionLabel('PRIVACY & SYSTEM'),
                  const SizedBox(height: 8),
                  _MenuGroupCard(
                    iconless: true,
                    children: [
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_share_listening_stats',
                        targetId: 'misc_share_listening_stats',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_stats_toggle'),
                          title: 'Track Listening Stats',
                          subtitle:
                              'Log local play counts and listening time for Stats insights',
                          value: settings.miscShareListeningStats,
                          onChanged: settingsCtrl.setMiscShareListeningStats,
                        ),
                      ),
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_show_crash_diagnostics',
                        targetId: 'misc_show_crash_diagnostics',
                        child: _SettingsToggleRow(
                          key: const Key('settings_misc_diagnostics_toggle'),
                          title: 'Verbose Debug Diagnostics',
                          subtitle:
                              'Emit playback lifecycle debug logs for troubleshooting',
                          value: settings.miscShowCrashDiagnostics,
                          onChanged: settingsCtrl.setMiscShowCrashDiagnostics,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const _SectionLabel('RESET'),
                  const SizedBox(height: 8),
                  _MenuGroupCard(
                    iconless: true,
                    children: [
                      _SettingsHighlightTarget(
                        active: highlightId == 'misc_reset_defaults',
                        targetId: 'misc_reset_defaults',
                        child: InkWell(
                          key: const Key('settings_reset_defaults_btn'),
                          onTap: () async {
                            JiggFeedback.playTap(ref);
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                backgroundColor: _settingsCardBg(context),
                                title: Text(
                                  'Reset Preferences?',
                                  style: context.text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                content: Text(
                                  'This restores playback, player, gesture, lyrics, and miscellaneous settings to their defaults. Your library, playlists, and account stay safe.',
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: Text(
                                      'Cancel',
                                      style: TextStyle(color: tokens.inkMuted),
                                    ),
                                  ),
                                  TextButton(
                                    key: const Key(
                                      'settings_reset_defaults_confirm',
                                    ),
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    child: Text(
                                      'Reset',
                                      style: TextStyle(
                                        color: tokens.coral,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true) {
                              await settingsCtrl.resetPreferencesToDefaults();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Settings restored to defaults',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Reset Settings to Defaults',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.titleSmall?.copyWith(
                                    fontSize: tokens.isAppleX ? 16 : 15,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing:
                                        tokens.isAppleX ? -0.18 : -0.15,
                                    color: tokens.isAppleX
                                        ? tokens.danger
                                        : tokens.coral,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Restore playback, player, gesture & lyrics preferences',
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.isAppleX
                                        ? AppleXSettings.secondary(context)
                                        : tokens.isMinxM3e
                                            ? MinxPalette.secondaryLabel(
                                                context,
                                              )
                                            : tokens.inkMuted,
                                    height: 1.32,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _IntegrationNavRow extends StatelessWidget {
  const _IntegrationNavRow({
    super.key,
    required this.svgAsset,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.icon,
    this.iconColor,
    this.badge,
    this.outlineIcon = false,
    this.enabled = true,
  });

  final String svgAsset;
  final IconData? icon;
  final Color? iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? badge;
  final bool outlineIcon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isAppleX) {
      if (!enabled) {
        return Semantics(
          enabled: false,
          hint: 'Fixed in AppleX',
          child: Opacity(
            opacity: .65,
            child: AppleXSettingsRow(
              title: title,
              trailing: Icon(
                CupertinoIcons.lock_fill,
                size: 16,
                color: context.tokens.ink,
              ),
            ),
          ),
        );
      }
      return AppleXSettingsRow(
        title: title,
        subtitle: subtitle,
        value: badge,
        onTap: onTap,
      );
    }
    final tokens = context.tokens;
    if (tokens.isClassic) {
      return ClassicSettingCard(
        artwork: svgAsset,
        fallbackIcon: icon,
        title: title,
        detail: subtitle,
        badge: badge,
        onTap: enabled ? onTap : null,
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMR = tokens.isMinxM3e;
    final classicTitleColor =
        isDark ? const Color(0xFFF2F2F7) : const Color(0xFF111114);
    final leadingIcon = !isMR
        ? _SettingsIconTile(
            tint: iconColor,
            child: ClassicSettingsIcons.build(
              ClassicSettingsIcons.resolveSvg(
                svgAsset: svgAsset,
                title: title,
                fallbackIcon: icon,
              ),
              context: context,
              size: 19,
            ),
          )
        : icon != null
            ? Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconColor != null
                      ? iconColor!.withAlpha(isDark ? 36 : 26)
                      : MinxPalette.elevatedFill(context),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Icon(
                    icon,
                    size: 18,
                    color: iconColor ?? MinxPalette.label(context),
                  ),
                ),
              )
            : outlineIcon
                ? Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: MinxPalette.elevatedFill(context),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Center(
                      child: buildInlineOrAssetSvg(
                        svgAsset,
                        size: 19,
                        colorFilter: ColorFilter.mode(
                          MinxPalette.label(context),
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  )
                : SizedBox(
                    width: 36,
                    height: 36,
                    child: buildInlineOrAssetSvg(
                      svgAsset,
                      size: 36,
                    ),
                  );
    return Semantics(
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.46,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(isMR ? 16 : 0),
            splashColor: MinxPalette.label(context).withAlpha(16),
            highlightColor: MinxPalette.label(context).withAlpha(8),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: isMR ? 13 : 11,
              ),
              child: Row(
                children: [
                  leadingIcon,
                  const SizedBox(width: 12),
                  Expanded(
                    child: isMR
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: context.text.titleSmall?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: -0.2,
                                  color: MinxPalette.label(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: MinxPalette.secondaryLabel(context),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -0.15,
                              color: classicTitleColor,
                            ),
                          ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 8),
                    isMR
                        ? MinxFidelityBadge(label: badge!)
                        : ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 110),
                            child: Text(
                              badge!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: ClassicSettingsIcons.valueTextColor(
                                  context,
                                ),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                  ],
                  if (enabled) ...[
                    const SizedBox(width: 8),
                    isMR
                        ? Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: MinxPalette.tertiaryLabel(context),
                          )
                        : ClassicSettingsIcons.build(
                            ClassicSettingsIcons.chevronRight,
                            context: context,
                            size: 16,
                            color: ClassicSettingsIcons.chevronColor(context),
                          ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SleepTimerPage extends ConsumerWidget {
  const _SleepTimerPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final timer = ref.watch(sleepTimerProvider);
    final ctrl = ref.read(sleepTimerProvider.notifier);

    const presets = [5, 15, 30, 45, 60];

    return Scaffold(
      key: const Key('sleep_timer_sheet'),
      backgroundColor: _settingsCanvasBg(context),
      body: SafeArea(
        child: Column(
          children: [
            _FullScreenMenuHeader(
              title: 'Sleep Timer',
              closeLabel: 'Close sleep timer',
              onClose: () {
                JiggFeedback.playTap(ref);
                ProfileMenuSheet._safePop(context);
              },
              trailing: timer.isActive
                  ? TextButton(
                      key: const Key('sleep_timer_turn_off_button'),
                      onPressed: () {
                        JiggFeedback.playTap(ref);
                        ctrl.cancel();
                        ProfileMenuSheet._safePop(context);
                      },
                      child: Text(
                        'Turn Off',
                        style: context.text.titleSmall?.copyWith(
                          color: tokens.danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
                physics: SkiftScrollPhysics.sheet,
                children: [
                  if (timer.isActive) ...[
                    TactileCard(
                      radius: 18,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            tokens.isAppleX
                                ? CupertinoIcons.moon_zzz_fill
                                : Icons.timer_outlined,
                            size: 20,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Pausing audio in ${timer.formattedRemaining}',
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    Text(
                      'Choose when playback should pause automatically.',
                      style: context.text.bodyMedium?.copyWith(
                        color: tokens.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: presets.map((mins) {
                      return Semantics(
                        button: true,
                        label: 'Set sleep timer for $mins minutes',
                        child: GestureDetector(
                          key: Key('sleep_timer_preset_$mins'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            JiggFeedback.playTap(ref);
                            ctrl.start(Duration(minutes: mins));
                            ProfileMenuSheet._safePop(context);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.surfaceHigh,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _settingsBorderColor(context)),
                            ),
                            child: Text(
                              '$mins min',
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  _MenuGroupCard(
                    iconless: true,
                    children: [
                      _SettingsToggleRow(
                        key: const Key('sleep_timer_fade_out_inline_toggle'),
                        title: 'Gentle Fade-Out',
                        subtitle:
                            'Smoothly lower volume during the final 15 seconds',
                        value: ref.watch(
                          appSettingsProvider.select(
                            (s) => s.sleepTimerFadeOut,
                          ),
                        ),
                        onChanged: ref
                            .read(appSettingsProvider.notifier)
                            .setSleepTimerFadeOut,
                      ),
                    ],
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

class _AboutSkiftPage extends ConsumerWidget {
  const _AboutSkiftPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    return Scaffold(
      key: const Key('about_skift_sheet'),
      backgroundColor: _settingsCanvasBg(context),
      body: SafeArea(
        child: Column(
          children: [
            _FullScreenMenuHeader(
              title: 'About Skift',
              closeLabel: 'Close about',
              onClose: () {
                JiggFeedback.playTap(ref);
                ProfileMenuSheet._safePop(context);
              },
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                physics: SkiftScrollPhysics.sheet,
                children: [
                  TactileCard(
                    radius: 22,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SvgPicture.asset(
                          tokens
                              .headerBannerAsset(Theme.of(context).brightness),
                          semanticsLabel: 'Skift',
                          height: 25,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'SKIFT MOBILE · VERSION 1.0.0+1',
                          style: SkiftTheme.mono(
                            color: tokens.inkMuted,
                            size: 10,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Multi-source streaming (YouTube Music, SoundCloud, Lossless FLAC), global Live Radio, offline Local Music Crate with private cover art, synced lyrics, AutoEQ calibration, and real-time Sound Studio effects.',
                          style: context.text.bodySmall?.copyWith(height: 1.55),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '© 2026 Skift contributors · GPL-3.0-only',
                    style: context.text.bodyMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Free to share and modify under GPLv3. No warranty.',
                    style: context.text.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Text('Source code', style: context.text.titleSmall),
                  SelectableText(skiftSourceUrl, style: context.text.bodySmall),
                  TextButton(
                    key: const Key('about_skift_licenses'),
                    onPressed: () => showLicensePage(
                      context: context,
                      applicationName: 'Skift',
                      applicationLegalese: '© 2026 Skift contributors · GPL-3.0-only',
                    ),
                    child: const Text('Open-source licenses'),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('about_skift_close_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: tokens.accent,
                        foregroundColor: tokens.onAccent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        JiggFeedback.playTap(ref);
                        ProfileMenuSheet._safePop(context);
                      },
                      child: const Text('Close'),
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

class _SoundEffectsConsolePage extends ConsumerWidget {
  const _SoundEffectsConsolePage({required this.title});

  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      key: const Key('profile_fx_console_page'),
      backgroundColor: context.tokens.isAppleX
          ? AppleXSettings.canvas(context)
          : SoundLabMinimalPalette.canvas(context),
      body: SafeArea(
        child: Column(
          children: [
            _FullScreenMenuHeader(
              title: title,
              closeLabel: 'Close sound effects console',
              onClose: () {
                JiggFeedback.playTap(ref);
                ProfileMenuSheet._safePop(context);
              },
            ),
            const Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: FxConsolePanel(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen settings page allowing users to hide regional/language music
/// (Indian, Arabic, Russian, K-Pop, etc.) and custom keywords from YouTube
/// Music discovery shelves on the Home screen.
class _YtmRegionFilterPage extends ConsumerStatefulWidget {
  const _YtmRegionFilterPage();

  @override
  ConsumerState<_YtmRegionFilterPage> createState() =>
      _YtmRegionFilterPageState();
}

class _YtmRegionFilterPageState extends ConsumerState<_YtmRegionFilterPage> {
  final _keywordCtrl = TextEditingController();

  @override
  void dispose() {
    _keywordCtrl.dispose();
    super.dispose();
  }

  void _addKeyword() {
    final text = _keywordCtrl.text.trim();
    if (text.isEmpty) return;
    ref.read(appSettingsProvider.notifier).addHiddenYtKeyword(text);
    _keywordCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final hiddenIds = settings.hiddenYtRegions;
    final customKeywords = settings.hiddenYtKeywords;
    final totalActive = settings.hiddenYtFilterCount;

    final isMR = tokens.isMinxM3e;
    return Scaffold(
      key: const Key('ytm_region_filter_page'),
      backgroundColor: context.tokens.isAppleX
          ? AppleXSettings.canvas(context)
          : SoundLabMinimalPalette.canvas(context),
      body: SafeArea(
        child: Column(
          children: [
            _FullScreenMenuHeader(
              title: 'Hide YT Music Regions',
              onClose: () {
                JiggFeedback.playTap(ref);
                ProfileMenuSheet._safePop(context);
              },
              trailing: totalActive > 0
                  ? TextButton(
                      key: const Key('ytm_region_filter_clear_all'),
                      onPressed: () {
                        JiggFeedback.playTap(ref);
                        ctrl.clearHiddenYtFilters();
                      },
                      child: Text(
                        'Clear all',
                        style: context.text.labelMedium?.copyWith(
                          color: isMR
                              ? MinxPalette.liveAccent(context)
                              : SkiftPalette.coralRed,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                physics: SkiftScrollPhysics.vertical,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: isMR ? 4 : 0),
                    child: Text(
                      'Hide regional music, languages, and matching shelves from YouTube Music Home and Mood feeds.',
                      style: context.text.bodySmall?.copyWith(
                        color: isMR
                            ? MinxPalette.secondaryLabel(context)
                            : tokens.inkMuted,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _SectionLabel('CUSTOM KEYWORDS TO HIDE'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('ytm_region_keyword_input'),
                          controller: _keywordCtrl,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _addKeyword(),
                          style: context.text.bodyMedium?.copyWith(
                            color: isMR ? MinxPalette.label(context) : tokens.ink,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: 'e.g. phonk, drill, artist name',
                            filled: true,
                            fillColor: isMR
                                ? MinxPalette.groupedSurface(context)
                                : tokens.surface,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: isMR ? 16 : 14,
                              vertical: isMR ? 13 : 11,
                            ),
                            border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(isMR ? 999 : 12),
                              borderSide: BorderSide(
                                color: isMR
                                    ? MinxPalette.glassBorder(context)
                                    : tokens.border,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(isMR ? 999 : 12),
                              borderSide: BorderSide(
                                color: isMR
                                    ? MinxPalette.glassBorder(context)
                                    : tokens.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(isMR ? 999 : 12),
                              borderSide: BorderSide(
                                color: isMR
                                    ? MinxPalette.label(context)
                                    : tokens.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        key: const Key('ytm_region_keyword_add_button'),
                        onPressed: () {
                          JiggFeedback.playTap(ref);
                          _addKeyword();
                        },
                        icon: Icon(
                          tokens.isAppleX
                              ? CupertinoIcons.eye_slash
                              : Icons.visibility_off_rounded,
                          size: 16,
                          color: isMR
                              ? MinxPalette.monoPillFg(context)
                              : tokens.onPureControl,
                        ),
                        label: const Text(
                          'Hide',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            letterSpacing: 0.1,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: isMR
                              ? MinxPalette.monoPillBg(context)
                              : (tokens.isMinimal
                                  ? tokens.pureControl
                                  : SkiftPalette.coralRed),
                          foregroundColor: isMR
                              ? MinxPalette.monoPillFg(context)
                              : tokens.onPureControl,
                          elevation: 0,
                          padding: EdgeInsets.symmetric(
                            horizontal: isMR ? 18 : 15,
                            vertical: isMR ? 13 : 12,
                          ),
                          shape: isMR
                              ? const StadiumBorder()
                              : RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                        ),
                      ),
                    ],
                  ),
                  if (customKeywords.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final kw in customKeywords)
                          InputChip(
                            key: Key('ytm_region_keyword_chip_$kw'),
                            label: Text(kw),
                            backgroundColor: isMR
                                ? MinxPalette.elevatedFill(context)
                                : tokens.surfaceHigh,
                            deleteIcon: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: isMR
                                  ? MinxPalette.secondaryLabel(context)
                                  : tokens.inkMuted,
                            ),
                            onDeleted: () => ctrl.removeHiddenYtKeyword(kw),
                            shape: isMR
                                ? StadiumBorder(
                                    side: BorderSide(
                                      color: MinxPalette.glassBorder(context),
                                    ),
                                  )
                                : RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(color: tokens.border),
                                  ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  const _SectionLabel('REGIONS & LANGUAGES'),
                  const SizedBox(height: 8),
                  _MenuGroupCard(
                    children: [
                      for (final region in YtmHiddenRegion.values)
                        _ProfileToggleRow(
                          key: Key('ytm_hide_region_${region.id}'),
                          svgAsset: 'assets/icons/jigg_region_filter.svg',
                          motion: JiggMotion.elasticPop,
                          iconAccent: hiddenIds.contains(region.id)
                              ? SkiftPalette.coralRed
                              : tokens.inkMuted,
                          leading: Opacity(
                            opacity: hiddenIds.contains(region.id) ? 0.55 : 1.0,
                            child: CountryFlagIcon(
                              countryCode: region.countryCode,
                              width: 24,
                              height: 17,
                              borderRadius: 4,
                            ),
                          ),
                          title: 'Hide ${region.label}',
                          subtitle: region.subtitle,
                          value: hiddenIds.contains(region.id),
                          onChanged: (_) => ctrl.toggleHiddenYtRegion(region.id),
                        ),
                    ],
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
