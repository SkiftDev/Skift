import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import '../../features/boombox/boombox_deck.dart' show boomBoxDeck;
import 'inline_svg_icons.dart';

abstract final class AppleXSettings {
  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
  static Color canvas(BuildContext context) =>
      _dark(context) ? Colors.black : const Color(0xfff2f2f7);
  static Color surface(BuildContext context) =>
      _dark(context) ? const Color(0xff1c1c1e) : Colors.white;
  static Color secondary(BuildContext context) =>
      _dark(context) ? const Color(0xffa1a1a8) : const Color(0xff68686e);
  static Color accent(BuildContext context) =>
      _dark(context) ? SkiftPalette.brandCream : const Color(0xff7a5622);
}

class AppleXSettingsHeader extends StatelessWidget
    implements PreferredSizeWidget {
  const AppleXSettingsHeader({
    super.key,
    required this.title,
    required this.onClose,
    required this.closeLabel,
    this.trailing,
    this.buttonKey,
  });

  final String title;
  final VoidCallback onClose;
  final String closeLabel;
  final Widget? trailing;
  final Key? buttonKey;

  @override
  Size get preferredSize => const Size.fromHeight(58);

  @override
  Widget build(BuildContext context) {
    final ink = context.tokens.ink;
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: preferredSize.height,
        child: NavigationToolbar(
          leading: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: IconButton(
              key: buttonKey,
              tooltip: closeLabel,
              onPressed: onClose,
              padding: const EdgeInsets.all(5),
              icon: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppleXSettings.surface(context),
                  border: Border.all(color: ink.withAlpha(34), width: .7),
                ),
                child: Icon(CupertinoIcons.arrow_left, size: 22, color: ink),
              ),
            ),
          ),
          middleSpacing: 6,
          middle: Semantics(
            header: true,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleMedium?.copyWith(
                color: ink,
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -.25,
              ),
            ),
          ),
          trailing: trailing,
        ),
      ),
    );
  }
}

class AppleXSettingsLabel extends StatelessWidget {
  const AppleXSettingsLabel(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 14, top: 6),
        child: Semantics(
          header: true,
          child: Text(
            label.toUpperCase(),
            style: context.text.bodySmall?.copyWith(
              color: AppleXSettings.secondary(context),
              fontSize: 13,
              fontWeight: FontWeight.w500,
              letterSpacing: .2,
            ),
          ),
        ),
      );
}

class AppleXSettingsGroup extends StatelessWidget {
  const AppleXSettingsGroup({
    super.key,
    required this.children,
    this.indent = 56,
  });
  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) => Material(
        color: AppleXSettings.surface(context),
        borderRadius: BorderRadius.circular(15),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, row) in children.indexed) ...[
              if (index > 0 &&
                  row is! Divider &&
                  children[index - 1] is! Divider)
                Divider(
                  height: .5,
                  thickness: .5,
                  indent: indent,
                  color: context.tokens.ink.withAlpha(49),
                ),
              row,
            ],
          ],
        ),
      );
}

/// Shared by the menu, its subpages and search results for the same features.
class AppleXSettingsIcon extends StatelessWidget {
  const AppleXSettingsIcon(this.feature, {super.key});
  final String feature;

  @override
  Widget build(BuildContext context) {
    if (feature == 'BoomBox Mode') {
      return Image.asset(
        boomBoxDeck,
        width: 30,
        height: 30,
        fit: BoxFit.contain,
        cacheWidth: 120,
        excludeFromSemantics: true,
      );
    }
    final brandSvgAsset = switch (feature) {
      'Last.fm Scrobbling' => kIntegrationLastFmIconAsset,
      'ListenBrainz' => kIntegrationListenBrainzIconAsset,
      'Discord Rich Presence' => kIntegrationDiscordIconAsset,
      _ => null,
    };
    if (brandSvgAsset != null) {
      final rawSvg = kInlineSvgIcons[brandSvgAsset];
      if (rawSvg != null) {
        return SizedBox.square(
          dimension: 30,
          child: Center(
            child: SvgPicture.string(
              rawSvg,
              width: 22,
              height: 22,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              colorFilter: ColorFilter.mode(
                context.tokens.ink,
                BlendMode.srcIn,
              ),
            ),
          ),
        );
      }
    }
    final icon = switch (feature) {
      'BoomBox Picks' => CupertinoIcons.sparkles,
      'Tapes' => CupertinoIcons.recordingtape,
      'Garage' => CupertinoIcons.slider_horizontal_3,
      'Play' => CupertinoIcons.hifispeaker_fill,
      'Create account' => CupertinoIcons.person_crop_circle_badge_plus,
      'QR login' ||
      'QR login · Link another device' =>
        CupertinoIcons.qrcode_viewfinder,
      'Sync with Skift Cloud' => CupertinoIcons.cloud_fill,
      'Security & password' => CupertinoIcons.lock_shield_fill,
      'Sync Spotify' => CupertinoIcons.arrow_2_circlepath,
      'Effect' ||
      'Personalization' ||
      'Active Effect & Reset to Normal' =>
        CupertinoIcons.slider_horizontal_3,
      'Quality' ||
      'Audio & Stream Quality' ||
      'Audio Quality & Providers' =>
        CupertinoIcons.waveform,
      'Local' || 'Download Location' => CupertinoIcons.folder_fill,
      'Listening Stats' ||
      'Track Listening Stats' =>
        CupertinoIcons.chart_bar_fill,
      'Appearance' => CupertinoIcons.paintbrush_fill,
      'Color Scheme & OLED' || 'Color Palette' => CupertinoIcons.color_filter,
      'Minimal Color' => CupertinoIcons.circle_lefthalf_fill,
      'App Settings' => CupertinoIcons.gear_alt_fill,
      'Hide YT Music Regions' => CupertinoIcons.globe,
      'Sounds' || 'Sounds & Motion' => CupertinoIcons.speaker_2_fill,
      'Reduce Motions' ||
      'Reduce motion' =>
        CupertinoIcons.circle_grid_hex_fill,
      'Search Genre Cards' => CupertinoIcons.square_grid_2x2_fill,
      'Moods & Genres in Library' => CupertinoIcons.music_note_list,
      'Offline Mode' => CupertinoIcons.wifi_slash,
      'Video Mode' => CupertinoIcons.video_camera_solid,
      'Sleep Timer' => CupertinoIcons.moon_zzz_fill,
      'Liked Music' => CupertinoIcons.heart_fill,
      'Buy me a coffee' => CupertinoIcons.gift_fill,
      'About Skift' => CupertinoIcons.info_circle_fill,
      'UI Style' => CupertinoIcons.rectangle_on_rectangle_angled,
      'Theme' || 'Theme Mode' => CupertinoIcons.circle_lefthalf_fill,
      'Music Player Appearance' => CupertinoIcons.play_rectangle_fill,
      'Navigation Menu' ||
      'Floating Pill & Glass Surface' =>
        CupertinoIcons.square_stack_3d_up_fill,
      'App Font' ||
      'Urbanist · Bricolage Grotesque · Plus Jakarta Sans' =>
        CupertinoIcons.textformat,
      'Screen Size' ||
      '75% · 100% · 125% Display Scale' =>
        CupertinoIcons.arrow_up_left_arrow_down_right,
      'UI Icons' ||
      'Aether · Groove · Classic · Studio · Lumino · Chroma · Prism · Frosted' =>
        CupertinoIcons.app_badge,
      'Provider Extensions' => CupertinoIcons.link,
      'Playback & Transitions' => CupertinoIcons.play_fill,
      'Player, Gestures & Lyrics' => CupertinoIcons.music_mic,
      'Storage, Offline & Backup' ||
      'Hi-Res & Local Backup Tools' =>
        CupertinoIcons.tray_arrow_down_fill,
      'Home-Screen Music Widget' => CupertinoIcons.rectangle_grid_1x2_fill,
      'Miscellaneous' => CupertinoIcons.ellipsis_circle_fill,
      'Car / DAP Mode' => CupertinoIcons.car_fill,
      'Gapless playback' ||
      'Gapless Queue Transitions' =>
        CupertinoIcons.forward_end_fill,
      'DJ Automix' ||
      'Automix DJ Transitions' ||
      'Mixing style' =>
        CupertinoIcons.wand_stars,
      'Crossfade' ||
      'Crossfade Duration' =>
        CupertinoIcons.arrow_right_arrow_left,
      'ReplayGain' ||
      'ReplayGain Loudness Normalization' =>
        CupertinoIcons.speaker_2_fill,
      'Preamp gain' || 'Preamp Gain' => CupertinoIcons.plusminus,
      'Confirm fixed volume' ||
      'Confirm Before Fixed USB Vol' =>
        CupertinoIcons.checkmark_shield_fill,
      'Pause before switching' ||
      'Auto-Pause on Fixed USB Vol' =>
        CupertinoIcons.pause_fill,
      'Lock fixed volume off' ||
      'Lock Fixed USB Vol Off' =>
        CupertinoIcons.lock_fill,
      'Prevent clipping' ||
      'Prevent Clipping Limiter' =>
        CupertinoIcons.shield_fill,
      'Preferred streaming codec' => CupertinoIcons.waveform,
      'Haptic Feedback' => CupertinoIcons.hand_raised_fill,
      'Cellular Data Saver' => CupertinoIcons.antenna_radiowaves_left_right,
      'Cache private covers' ||
      'Auto-Cache Private Covers' =>
        CupertinoIcons.photo_fill,
      'Keep Screen Awake' => CupertinoIcons.sun_max_fill,
      'Hide Status Bar' => CupertinoIcons.eye_slash_fill,
      'Show Format & Bitrate Badges' => CupertinoIcons.tag_fill,
      'Hide Home Track Indicators' => CupertinoIcons.house_fill,
      'Compact Track Rows' => CupertinoIcons.list_bullet,
      'Autoplay' ||
      'Autoplay Similar Tracks' =>
        CupertinoIcons.play_circle_fill,
      'Open player on play' ||
      'Auto-Open Player on Play' =>
        CupertinoIcons.arrow_up_circle_fill,
      'Open player on lyrics' ||
      'Open Player on Lyrics' =>
        CupertinoIcons.text_bubble_fill,
      'Pause when muted' ||
      'Pause When Muted' =>
        CupertinoIcons.speaker_slash_fill,
      'Shuffle new queues' ||
      'Auto-Shuffle New Queues' =>
        CupertinoIcons.shuffle,
      'Skip Short Audio Clips' => CupertinoIcons.forward_fill,
      'Pause on disconnect' ||
      'Pause on Audio Disconnect' =>
        CupertinoIcons.headphones,
      'Save Search History' => CupertinoIcons.clock_fill,
      'Auto-Fetch Synced Lyrics' => CupertinoIcons.text_quote,
      'Include Live Performances' => CupertinoIcons.mic_fill,
      'Hide Duplicate Tracks' => CupertinoIcons.doc_on_doc_fill,
      'Verbose Debug Diagnostics' => CupertinoIcons.wrench_fill,
      'Show total duration' ||
      'Show Total Duration in Player' =>
        CupertinoIcons.stopwatch_fill,
      'NCS visualizer button' ||
      'NCS Visualizer Button (Classic · Default)' =>
        CupertinoIcons.waveform,
      'Double-tap cover' ||
      'Double-Tap Cover Action' =>
        CupertinoIcons.hand_raised_fill,
      'Swipe cover to skip' ||
      'Swipe Cover to Skip' =>
        CupertinoIcons.hand_draw_fill,
      'Swipe mini-player to skip' ||
      'Mini-Player Swipe to Skip' =>
        CupertinoIcons.arrow_left_right,
      'Mini-player progress bar' ||
      'Mini-Player Progress Bar' =>
        CupertinoIcons.minus_circle_fill,
      'Font Size' ||
      'Text size' ||
      'Lyrics Text Size' =>
        CupertinoIcons.textformat_size,
      'Alignment' || 'Lyrics Alignment' => CupertinoIcons.text_alignleft,
      'Auto-romanize lyrics' || 'Auto-Romanize Lyrics' => CupertinoIcons.globe,
      'Seek interval' || 'Seek Step Interval' => CupertinoIcons.goforward_10,
      'Restart with Previous' ||
      'Previous Button Restart Threshold' =>
        CupertinoIcons.backward_end_fill,
      'Fade on play and pause' ||
      'Smooth Play / Pause Fade' =>
        CupertinoIcons.playpause_fill,
      'Sleep timer fade' ||
      'Gentle Fade-Out' ||
      'Sleep Timer Gentle Fade-Out' =>
        CupertinoIcons.moon_fill,
      'Volume limit' || 'Safe Hearing Volume Limiter' => CupertinoIcons.ear,
      'Default Launch Tab' => CupertinoIcons.house_fill,
      'Reset Settings to Defaults' => CupertinoIcons.arrow_counterclockwise,
      'Display name' => CupertinoIcons.person_fill,
      'Change email address' => CupertinoIcons.envelope_fill,
      'Email verification' => CupertinoIcons.checkmark_seal_fill,
      'Change password' => CupertinoIcons.lock_fill,
      'Send password reset email' => CupertinoIcons.paperplane_fill,
      'Refresh account session' => CupertinoIcons.arrow_clockwise,
      'Sign out other devices' => CupertinoIcons.desktopcomputer,
      'Cloud snapshots & backups' => CupertinoIcons.cloud_upload_fill,
      'Export account & library data' => CupertinoIcons.square_arrow_up_fill,
      'Reset local sync timestamp' => CupertinoIcons.clock_fill,
      'Sign out of this device' ||
      'Sign out of all devices' =>
        CupertinoIcons.square_arrow_right,
      'Classic · Immersive · Vinyl · Horizon · Stack · Luma' =>
        CupertinoIcons.play_rectangle_fill,
      'Stream quality' => CupertinoIcons.waveform,
      'Clean up video titles' ||
      'Background Motion & Particles' =>
        CupertinoIcons.sparkles,
      'Glass panel' => CupertinoIcons.rectangle_on_rectangle,
      'Animate artwork' => CupertinoIcons.photo_fill,
      'Synced lyrics' ||
      'Flash Lyrics' ||
      'Curved Flashing Lyrics' =>
        CupertinoIcons.text_bubble_fill,
      'Show clock' => CupertinoIcons.clock_fill,
      'Time remaining' => CupertinoIcons.timer,
      'Start with touch lock' => CupertinoIcons.lock_fill,
      'Black and white' => CupertinoIcons.circle_lefthalf_fill,
      'Adaptive Player Theme' ||
      'Color Palette Picker' =>
        CupertinoIcons.paintbrush_fill,
      'NCS Visualizer' ||
      'Bit-Perfect & Signal Path' =>
        CupertinoIcons.waveform,
      'Vinyl Only Stage' ||
      'Full-Fit Vinyl Cover' =>
        CupertinoIcons.music_note_2,
      'Reduce Glow' => CupertinoIcons.sun_min_fill,
      'Chroma Split Canvas' => CupertinoIcons.rectangle_split_3x1_fill,
      'Syncing to Skift Cloud...' ||
      'Sync library & presets now' =>
        CupertinoIcons.cloud_upload_fill,
      'Pulling from Cloud...' ||
      'Pull latest from Skift Cloud' =>
        CupertinoIcons.cloud_download_fill,
      'Skift Cloud Account' => CupertinoIcons.person_crop_circle_fill,
      'Syncing Spotify playlists...' ||
      'Sync Spotify playlists' =>
        CupertinoIcons.arrow_2_circlepath,
      'Dolby Atmos' => CupertinoIcons.headphones,
      _ when feature.endsWith(' OAuth') =>
        CupertinoIcons.person_crop_circle_fill,
      _ when feature.startsWith('Active effect:') =>
        CupertinoIcons.slider_horizontal_3,
      _ when feature.contains('downloaded') =>
        CupertinoIcons.arrow_down_circle_fill,
      _ => CupertinoIcons.settings,
    };
    return SizedBox.square(
      dimension: 30,
      child: Center(
        child: Icon(icon, color: context.tokens.ink, size: 22),
      ),
    );
  }
}

class AppleXSettingsRow extends StatelessWidget {
  const AppleXSettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.leading,
    this.trailing,
    this.showIcon = true,
    this.destructive = false,
    this.horizontalPadding = 14,
  });
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;
  final bool showIcon;
  final bool destructive;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final ink = context.tokens.ink;
    final secondary = AppleXSettings.secondary(context);
    final detail = context.text.bodySmall?.copyWith(
      fontSize: 13,
      height: 1.3,
      letterSpacing: -.05,
      color: secondary,
      fontWeight: FontWeight.w400,
    );
    final stackValue = MediaQuery.textScalerOf(context).scale(16) > 20 ||
        MediaQuery.sizeOf(context).width < 355;
    final leadingIcon = leading ?? (showIcon ? AppleXSettingsIcon(title) : null);
    return InkWell(
      onTap: onTap,
      splashFactory: NoSplash.splashFactory,
      highlightColor: ink.withAlpha(22),
      child: Container(
        constraints: const BoxConstraints(minHeight: 51),
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 10,
        ),
        child: Row(
          children: [
            if (leadingIcon != null) ...[
              leadingIcon,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.text.bodyMedium?.copyWith(
                      fontSize: 16,
                      height: 1.25,
                      letterSpacing: -.18,
                      fontWeight: FontWeight.w500,
                      color: destructive ? context.tokens.danger : ink,
                    ),
                  ),
                  if (subtitle?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 3),
                    Tooltip(
                      message: subtitle!,
                      excludeFromSemantics: true,
                      child: Text(
                        subtitle!,
                        style: detail,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  if (stackValue && value != null) Text(value!, style: detail),
                ],
              ),
            ),
            if (!stackValue && value != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  value!,
                  textAlign: TextAlign.end,
                  style: detail?.copyWith(fontSize: 14),
                ),
              ),
            ],
            if (trailing != null || onTap != null) ...[
              const SizedBox(width: 8),
              trailing ??
                  Icon(
                    CupertinoIcons.chevron_forward,
                    size: 16,
                    color: ink.withAlpha(103),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
