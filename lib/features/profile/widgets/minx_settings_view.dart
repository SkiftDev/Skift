import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart';
import '../../../core/stats/listening_stats_service.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../shared/widgets/inline_svg_icons.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import '../../../shared/widgets/tyfs_widgets.dart';
import '../../auth/auth_screen.dart';
import '../../boombox/boombox_mode.dart';
import '../../stats/listening_stats_sheet.dart';
import '../account_settings_page.dart';
import '../bug_report_sheet.dart';
import '../profile_avatar_picker_sheet.dart';
import '../qr_device_login_sheet.dart';
import '../../../shared/widgets/expressive_settings_controls.dart';
import 'expressive_settings.dart';
import 'settings_shortcuts.dart';
import 'settings_search_bar.dart';

/// MinX-M3E **Settings** view rendered by [ProfileMenuSheet].
///
/// Mirrors MinX-M3E's iOS inset grouped Settings hierarchy (rounded-square icon
/// tiles, indented hairline dividers, live value badges) paired with MinX-M3E's
/// monochrome Liquid Glass account card, telemetry pills, and instant UI Style
/// switcher back to Classic whenever desired.
class MinxSettingsView extends ConsumerWidget {
  const MinxSettingsView({
    required this.onOpenAuth,
    required this.onOpenAppearance,
    required this.onOpenAppSettings,
    this.onSearch,
    required this.onOpenRegionFilter,
    required this.onOpenSleepTimer,
    required this.onOpenAbout,
    required this.onOpenEffectsConsole,
    required this.onOpenLiked,
    required this.onOpenCrate,
    required this.onOpenBuyMeACoffee,
    this.onOpenBugReport,
    super.key,
  });

  final ValueChanged<AuthMode> onOpenAuth;
  final VoidCallback onOpenAppearance;
  final VoidCallback onOpenAppSettings;
  final VoidCallback? onSearch;
  final VoidCallback onOpenRegionFilter;
  final VoidCallback onOpenSleepTimer;
  final VoidCallback onOpenAbout;
  final VoidCallback onOpenEffectsConsole;
  final VoidCallback onOpenLiked;
  final VoidCallback onOpenCrate;
  final VoidCallback onOpenBuyMeACoffee;
  final VoidCallback? onOpenBugReport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final sleepTimer = ref.watch(sleepTimerProvider);
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final weeklyStats =
        ref.watch(listeningStatsProvider).summarize(ListeningStatsRange.week7d);

    final themeName = switch (themeMode) {
      ThemeMode.dark => 'Dark',
      ThemeMode.light => 'Light',
      ThemeMode.system => 'System',
    };

    final dark = MinxPalette.isDark(context);
    final expressive = MinxPalette.isExpressive(context);
    final expressiveIcons = MinxPalette.useExpressiveIcons(context);
    final appearanceColor = expressiveIcons
        ? (dark ? const Color(0xFFB59AE8) : const Color(0xFF7B5FB8))
        : MinxPalette.accentPinkDark;
    final appSettingsColor = expressiveIcons
        ? (dark ? const Color(0xFF8BB8E8) : const Color(0xFF4A78A8))
        : MinxPalette.accentBlueDark;
    final regionColor = expressiveIcons
        ? (dark ? const Color(0xFFE098A6) : const Color(0xFFB05C6E))
        : MinxPalette.accentRedDark;
    final soundColor = expressiveIcons
        ? (dark ? const Color(0xFF84C9C2) : const Color(0xFF3E8C84))
        : MinxPalette.accentTealDark;
    final motionColor = expressiveIcons
        ? (dark ? const Color(0xFF9EAEE6) : const Color(0xFF5A6CA8))
        : MinxPalette.accentBlueDark;
    final offlineColor = expressiveIcons
        ? (dark ? const Color(0xFFDFB885) : const Color(0xFF9E753E))
        : MinxPalette.accentOrangeDark;
    final videoColor = expressiveIcons
        ? (dark ? const Color(0xFFDDA0B8) : const Color(0xFFA65B7A))
        : MinxPalette.accentRedDark;
    final likedColor = expressiveIcons
        ? (dark ? const Color(0xFFE598AC) : const Color(0xFFB8546E))
        : MinxPalette.accentRedDark;
    final statsColor = expressiveIcons
        ? (dark ? const Color(0xFF8FD1A4) : const Color(0xFF3F8256))
        : MinxPalette.accentGreenDark;
    final sleepColor = expressiveIcons
        ? (dark ? const Color(0xFFA9A2E6) : const Color(0xFF635CA8))
        : MinxPalette.accentTealDark;
    final coffeeColor = expressiveIcons
        ? (dark ? const Color(0xFFD9B282) : const Color(0xFF966E3D))
        : const Color(0xFFD97706);
    final aboutColor = dark ? const Color(0xFFA8B0C2) : const Color(0xFF626B7D);

    Widget group({required List<Widget> children}) => expressive
        ? ExpressiveSettingsGroup(children: children)
        : MinxGroupedCard(children: children);
    Widget heading(String title) => expressive
        ? Padding(
            padding: const EdgeInsets.only(top: 22, bottom: 8),
            child: ExpressiveSettingsLabel(title))
        : MinxSectionHeader(
            title: title,
            uppercase: true,
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 8));
    Widget toggle(
            {required bool value, required ValueChanged<bool> onChanged}) =>
        expressive
            ? ExpressiveSettingsSwitch(value: value, onChanged: onChanged)
            : SkiftLuxurySwitch(value: value, onChanged: onChanged);

    final count = expressive
        ? ref.watch(localLibraryProvider.select((state) => state.tracks.length))
        : 0;
    final playbackRows = <Widget>[
      MinxGroupedRow(
        icon:
            expressiveIcons ? Icons.cloud_off_rounded : Icons.wifi_off_rounded,
        iconColor: offlineColor,
        title: 'Offline Mode',
        subtitle: settings.offlineMode
            ? 'Local & downloaded only'
            : 'Online streaming enabled',
        showChevron: false,
        onTap: expressive
            ? () => settingsCtrl.setOfflineMode(!settings.offlineMode)
            : null,
        trailing: toggle(
          value: settings.offlineMode,
          onChanged: settingsCtrl.setOfflineMode,
        ),
      ),
      MinxGroupedRow(
        icon: expressiveIcons
            ? Icons.smart_display_rounded
            : Icons.ondemand_video_rounded,
        iconColor: videoColor,
        title: 'Video Mode',
        subtitle: settings.videoModeEnabled
            ? 'Music videos available'
            : 'Audio-only playback',
        showChevron: false,
        onTap: expressive
            ? () => settingsCtrl.setVideoModeEnabled(!settings.videoModeEnabled)
            : null,
        trailing: toggle(
          value: settings.videoModeEnabled,
          onChanged: settingsCtrl.setVideoModeEnabled,
        ),
      ),
    ];
    final likedRow = MinxGroupedRow(
      icon: Icons.favorite_rounded,
      iconColor: likedColor,
      title: 'Liked Music',
      onTap: onOpenLiked,
    );
    return Scaffold(
      key: const Key('minx_settings_view'),
      backgroundColor: MinxPalette.canvas(context),
      body: SafeArea(
        child: Column(
          children: [
            // MinX-M3E large header with circular glass Close button
            MinxGlassHeader(
              key: const Key('minx_settings_header'),
              title: 'Settings',
              actions: [
                if (expressive)
                  PopupMenuButton<bool>(
                    tooltip: 'View mode',
                    icon: Icon(settings.bigSettingsCards
                        ? Icons.grid_view_rounded
                        : Icons.view_agenda_outlined),
                    onSelected: settingsCtrl.setBigSettingsCards,
                    itemBuilder: (_) => [
                      CheckedPopupMenuItem(
                        value: true,
                        checked: settings.bigSettingsCards,
                        child: const Text('Big cards'),
                      ),
                      CheckedPopupMenuItem(
                        value: false,
                        checked: !settings.bigSettingsCards,
                        child: const Text('Compact'),
                      ),
                    ],
                  ),
                if (expressive)
                  IconButton.filledTonal(
                    key: const Key('profile_search_settings'),
                    icon: const Icon(Icons.search_rounded),
                    tooltip: 'Search settings',
                    onPressed: onSearch ?? onOpenAppSettings,
                  ),
                MinxGlassIconButton(
                  key: const Key('minx_settings_close_btn'),
                  icon: Icons.close_rounded,
                  tooltip: 'Close settings',
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),

            Expanded(
              child: ListView(
                physics: SkiftScrollPhysics.vertical,
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 36),
                children: [
                  if (!expressive) ...[
                    SettingsSearchBar.shortcut(
                      key: const Key('profile_search_settings'),
                      onTap: onSearch ?? onOpenAppSettings,
                    ),
                    const SizedBox(height: 16),
                  ],
                  // 1. Account Card (plain low-glare surface)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: MinxPalette.groupedSurface(context),
                      borderRadius: BorderRadius.circular(
                        MinxPalette.isExpressive(context)
                            ? 24
                            : MinxPalette.radiusCard + 2,
                      ),
                      border: Border.all(
                        color: MinxPalette.glassBorder(context),
                        width: 0.75,
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Builder(
                              builder: (context) {
                                final effectiveAvatarUrl =
                                    settings.effectiveAvatarUrlFor(user);
                                final hasCustomAvatar =
                                    (effectiveAvatarUrl ?? '')
                                        .trim()
                                        .isNotEmpty;
                                void openAvatarPicker() {
                                  JiggFeedback.playTap(ref);
                                  ProfileAvatarPickerSheet.show(
                                    context,
                                    initialAvatarUrl: effectiveAvatarUrl,
                                  );
                                }

                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Semantics(
                                      button: true,
                                      label: 'Customize profile icon',
                                      child: hasCustomAvatar
                                          ? TyfsAvatarBadge(
                                              key: const Key(
                                                'minx_profile_avatar_edit_button',
                                              ),
                                              size: 50,
                                              initials: user?.initials,
                                              imageUrl: effectiveAvatarUrl,
                                              onTap: openAvatarPicker,
                                            )
                                          : GestureDetector(
                                              key: const Key(
                                                'minx_profile_avatar_edit_button',
                                              ),
                                              onTap: openAvatarPicker,
                                              child: ClipOval(
                                                child: SvgPicture.string(
                                                  skiftGuestAvatarPaperSvg(
                                                    isDark: MinxPalette.isDark(
                                                      context,
                                                    ),
                                                  ),
                                                  width: 50,
                                                  height: 50,
                                                  semanticsLabel:
                                                      'Profile avatar',
                                                ),
                                              ),
                                            ),
                                    ),
                                    Positioned(
                                      right: -2,
                                      bottom: -2,
                                      child: IgnorePointer(
                                        child: Container(
                                          width: 19,
                                          height: 19,
                                          decoration: BoxDecoration(
                                            color: MinxPalette.monoPillBg(
                                              context,
                                            ),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: MinxPalette.groupedSurface(
                                                context,
                                              ),
                                              width: 1.8,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.edit_rounded,
                                            size: 10.5,
                                            color: MinxPalette.monoPillFg(
                                              context,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    user?.displayName ?? 'Guest Listener',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.3,
                                      color: MinxPalette.label(context),
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    user?.email ??
                                        'Sign in to sync library & presets',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color:
                                          MinxPalette.secondaryLabel(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (user != null)
                              MinxGlassIconButton(
                                icon: Icons.chevron_right_rounded,
                                size: 34,
                                iconSize: 19,
                                tooltip: 'Account settings',
                                onTap: () => AccountSettingsPage.show(context),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: user == null
                              ? [
                                  Expanded(
                                    child: _MinxPillCTA(
                                      label: 'Sign In',
                                      primary: true,
                                      onTap: () => onOpenAuth(AuthMode.signIn),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _MinxPillCTA(
                                      label: 'Create Account',
                                      primary: false,
                                      onTap: () => onOpenAuth(AuthMode.signUp),
                                    ),
                                  ),
                                ]
                              : [
                                  Expanded(
                                    child: _MinxPillCTA(
                                      label: 'Account',
                                      primary: true,
                                      onTap: () =>
                                          AccountSettingsPage.show(context),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _MinxPillCTA(
                                      label: 'QR Link',
                                      primary: false,
                                      onTap: () =>
                                          QrDeviceLoginSheet.show(context),
                                    ),
                                  ),
                                ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (expressive) ...[
                    AudioShortcuts(onSound: onOpenEffectsConsole),
                    heading('Preferences'),
                    SettingsDestinations(big: settings.bigSettingsCards, rows: [
                      MinxGroupedRow(
                          key: const Key('minx_settings_appearance_row'),
                          icon: Icons.palette_rounded,
                          iconColor: MinxPalette.expressivePrimary(context),
                          title: 'Appearance',
                          subtitle:
                              '$themeName \u00b7 ${context.tokens.minxM3eColorScheme.label}',
                          onTap: onOpenAppearance),
                      MinxGroupedRow(
                          key: const Key('minx_settings_app_settings_row'),
                          icon: Icons.tune_rounded,
                          iconColor: appSettingsColor,
                          title: 'App Settings',
                          subtitle: 'Playback, storage & integrations',
                          onTap: onOpenAppSettings),
                    ]),
                    heading('Your Music'),
                    SettingsDestinations(big: settings.bigSettingsCards, rows: [
                      MinxGroupedRow(
                          key: const Key('profile_stat_vault_tile'),
                          icon: Icons.library_music_rounded,
                          iconColor: soundColor,
                          title: 'Local Library',
                          subtitle: '$count ${count == 1 ? "track" : "tracks"}',
                          onTap: onOpenCrate),
                      likedRow,
                      MinxGroupedRow(
                          key: const Key('minx_settings_listening_stats_row'),
                          icon: Icons.bar_chart_rounded,
                          iconColor: statsColor,
                          title: 'Listening Stats',
                          subtitle: weeklyStats.hasData
                              ? '${ListeningStatsFormatter.formatDuration(weeklyStats.totalListenedSec)} this week'
                              : '0 min this week',
                          onTap: () => ListeningStatsPage.open(context)),
                    ]),
                  ] else ...[
                    SettingsShortcuts(
                      onOpenEffects: onOpenEffectsConsole,
                      onOpenCrate: onOpenCrate,
                    ),

                    // 2.5. Your Listening Stats hub
                    const MinxSectionHeader(
                      title: 'Your Listening',
                      uppercase: true,
                      padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
                    ),
                    MinxGroupedCard(
                      children: [
                        MinxGroupedRow(
                          key: const Key('minx_settings_listening_stats_row'),
                          icon: expressiveIcons
                              ? Icons.insights_rounded
                              : Icons.bar_chart_rounded,
                          iconColor: statsColor,
                          title: 'Listening Stats',
                          subtitle: weeklyStats.hasData
                              ? '${ListeningStatsFormatter.formatDuration(weeklyStats.totalListenedSec)} this week · ${weeklyStats.totalPlays} ${weeklyStats.totalPlays == 1 ? 'play' : 'plays'}${weeklyStats.topArtist != null ? ' · ${weeklyStats.topArtist!.name}' : ''}'
                              : 'Time listened, streaks, top artists & rhythm',
                          badgeText: weeklyStats.currentStreakDays > 0
                              ? '${weeklyStats.currentStreakDays}D'
                              : (weeklyStats.hasData
                                  ? ListeningStatsFormatter.formatDuration(
                                      weeklyStats.totalListenedSec,
                                    )
                                  : null),
                          badgeColor: weeklyStats.hasData ? statsColor : null,
                          onTap: () => ListeningStatsPage.open(context),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    const BoomBoxEntry(),
                    // 3. Preferences inset grouped card
                    const MinxSectionHeader(
                      title: 'Preferences',
                      uppercase: true,
                      padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
                    ),
                    MinxGroupedCard(
                      children: [
                        MinxGroupedRow(
                          key: const Key('minx_settings_appearance_row'),
                          icon: expressiveIcons
                              ? Icons.auto_awesome_rounded
                              : Icons.palette_outlined,
                          iconColor: appearanceColor,
                          title: 'Appearance',
                          subtitle: '$themeName · ${settings.uiStyle.label}',
                          onTap: onOpenAppearance,
                        ),
                        MinxGroupedRow(
                          key: const Key('minx_settings_app_settings_row'),
                          icon: expressiveIcons
                              ? Icons.tune_rounded
                              : Icons.settings_outlined,
                          iconColor: appSettingsColor,
                          title: 'App Settings',
                          subtitle: 'Playback, quality, storage & integrations',
                          onTap: onOpenAppSettings,
                        ),
                        MinxGroupedRow(
                          icon: expressiveIcons
                              ? Icons.travel_explore_rounded
                              : Icons.public_off_outlined,
                          iconColor: regionColor,
                          title: 'Hide YT Music Regions',
                          badgeText: settings.hiddenYtFilterCount > 0
                              ? '${settings.hiddenYtFilterCount} HIDDEN'
                              : 'OFF',
                          onTap: onOpenRegionFilter,
                        ),
                      ],
                    ),
                  ],
                  // 5. Sounds & Motion inset grouped card
                  heading('Sounds & Motion'),
                  group(
                    children: [
                      MinxGroupedRow(
                        icon: expressiveIcons
                            ? Icons.spatial_audio_off_rounded
                            : Icons.volume_up_outlined,
                        iconColor: soundColor,
                        title: 'Tactile Sounds',
                        subtitle: settings.soundsEnabled
                            ? 'Click feedback enabled'
                            : 'Muted',
                        showChevron: false,
                        onTap: expressive
                            ? () => settingsCtrl
                                .setSoundsEnabled(!settings.soundsEnabled)
                            : null,
                        trailing: toggle(
                          value: settings.soundsEnabled,
                          onChanged: settingsCtrl.setSoundsEnabled,
                        ),
                      ),
                      MinxGroupedRow(
                        icon: expressiveIcons
                            ? Icons.blur_off_rounded
                            : Icons.motion_photos_off_outlined,
                        iconColor: motionColor,
                        title: 'Reduce Motion & Blur',
                        subtitle: settings.reduceMotion
                            ? 'Static glass & minimal motion'
                            : 'Dynamic haze & spring motion',
                        showChevron: false,
                        onTap: expressive
                            ? () => settingsCtrl
                                .setReduceMotion(!settings.reduceMotion)
                            : null,
                        trailing: toggle(
                          value: settings.reduceMotion,
                          onChanged: settingsCtrl.setReduceMotion,
                        ),
                      ),
                      if (!expressive) ...playbackRows,
                    ],
                  ),

                  if (expressive) ...[
                    heading('Playback & Streaming'),
                    group(children: [
                      ...playbackRows,
                      MinxGroupedRow(
                        icon: expressiveIcons
                            ? Icons.travel_explore_rounded
                            : Icons.public_off_outlined,
                        iconColor: regionColor,
                        title: 'Hide YT Music Regions',
                        badgeText: settings.hiddenYtFilterCount > 0
                            ? '${settings.hiddenYtFilterCount} HIDDEN'
                            : 'OFF',
                        onTap: onOpenRegionFilter,
                      ),
                    ]),
                    const SizedBox(height: 16),
                    const BoomBoxEntry(),
                  ],
                  // 6. Utilities & Support
                  heading('Tools & About'),
                  group(
                    children: [
                      if (!expressive) likedRow,
                      MinxGroupedRow(
                        icon: expressiveIcons
                            ? Icons.bedtime_rounded
                            : Icons.bedtime_outlined,
                        iconColor: sleepColor,
                        title: 'Sleep Timer',
                        badgeText: sleepTimer.isActive
                            ? sleepTimer.formattedRemaining
                            : null,
                        onTap: onOpenSleepTimer,
                      ),
                      MinxGroupedRow(
                        icon: expressiveIcons
                            ? Icons.local_cafe_rounded
                            : Icons.coffee_rounded,
                        iconColor: coffeeColor,
                        title: 'Buy me a coffee',
                        badgeText: 'SUPPORT',
                        onTap: onOpenBuyMeACoffee,
                      ),
                      MinxGroupedRow(
                        key: const Key('minx_report_bug_item'),
                        icon: Icons.bug_report_rounded,
                        iconColor: expressiveIcons
                            ? const Color(0xFFFF6B57)
                            : null,
                        monochromeIcon: !expressiveIcons,
                        title: 'Report a bug',
                        onTap: onOpenBugReport ??
                            () => BugReportSheet.show(context),
                      ),
                      MinxGroupedRow(
                        icon: expressiveIcons
                            ? Icons.verified_rounded
                            : Icons.info_outline_rounded,
                        iconColor: expressiveIcons ? aboutColor : null,
                        monochromeIcon: !expressiveIcons,
                        title: 'About Skift',
                        onTap: onOpenAbout,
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

class _MinxPillCTA extends StatelessWidget {
  const _MinxPillCTA({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final expressive = MinxPalette.isExpressive(context);
    final bg = primary
        ? MinxPalette.monoPillBg(context)
        : MinxPalette.elevatedFill(context);
    final fg =
        primary ? MinxPalette.monoPillFg(context) : MinxPalette.label(context);
    final radius = BorderRadius.circular(expressive ? 999 : 11);

    return Material(
      color: bg,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          height: 38,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
