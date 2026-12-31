import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../shared/widgets/library_interactions.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/downloads/music_download_controller.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/spotify/multi_provider_playlist_importer.dart';
import '../../../core/spotify/spotify_playlist_models.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/classic_settings_icons.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/track_download_share_actions.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import '../../auth/widgets/auth_brand_artwork.dart';
import 'apple_x_empty_collection.dart';
import 'collection_hero.dart';
import 'library_icon.dart';
import 'playlist_detail_page.dart';

const Color _kSpotifyGreen = Color(0xFF1DB954);

Color _sourceAccentColor(
  PlaylistImportSource source,
  bool isMinimal,
  Color fallback,
) {
  if (isMinimal) return fallback;
  return switch (source) {
    PlaylistImportSource.spotify => _kSpotifyGreen,
    PlaylistImportSource.tidal => const Color(0xFF22D3EE),
    PlaylistImportSource.youtubeMusic => const Color(0xFFFF2D55),
    PlaylistImportSource.deezer => const Color(0xFFA855F7),
    PlaylistImportSource.appleMusic => const Color(0xFFFA243C),
    PlaylistImportSource.soundcloud => const Color(0xFFFF6A00),
    PlaylistImportSource.qobuz => const Color(0xFF3B82F6),
    PlaylistImportSource.tracklist => const Color(0xFF10B981),
  };
}

/// Authentic full-color brand vector icons for every supported playlist
/// import provider (Spotify, Tidal, YouTube Music, Deezer, Apple Music,
/// SoundCloud, Qobuz, and M3U / Tracklist).
class _PlaylistSourceGlyph extends StatelessWidget {
  const _PlaylistSourceGlyph({
    required this.source,
    this.size = 16,
  });

  final PlaylistImportSource source;
  final double size;

  /// Official Tidal badge: obsidian rounded square + 4-diamond T-mark.
  static const String _tidalSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <rect x="1.5" y="1.5" width="45" height="45" rx="11.5" fill="#0B0C10" stroke="#FFFFFF" stroke-opacity="0.22" stroke-width="1.5"/>
  <path d="M13 15.6L18.4 21L13 26.4L7.6 21Z" fill="#FFFFFF"/>
  <path d="M24 15.6L29.4 21L24 26.4L18.6 21Z" fill="#FFFFFF"/>
  <path d="M35 15.6L40.4 21L35 26.4L29.6 21Z" fill="#FFFFFF"/>
  <path d="M24 26.6L29.4 32L24 37.4L18.6 32Z" fill="#FFFFFF"/>
</svg>
''';

  /// Official YouTube Music badge: red circle + white inner ring + play triangle
  /// (matches `assets/icons/yt_music.svg`).
  static const String _ytMusicSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#FF0000"/>
  <circle cx="24" cy="24" r="13.5" stroke="#FFFFFF" stroke-width="2.2"/>
  <path d="M20.4 17.6L31.2 24L20.4 30.4Z" fill="#FFFFFF"/>
</svg>
''';

  /// Official modern Deezer badge: signature #A238FF purple + beating
  /// equalizer-bar heart mark.
  static const String _deezerSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <rect x="1" y="1" width="46" height="46" rx="12" fill="#A238FF"/>
  <rect x="11.5" y="17" width="3.6" height="10" rx="1.8" fill="#FFFFFF"/>
  <rect x="16.9" y="12.5" width="3.6" height="19" rx="1.8" fill="#FFFFFF"/>
  <rect x="22.2" y="15.5" width="3.6" height="20" rx="1.8" fill="#FFFFFF"/>
  <rect x="27.5" y="12.5" width="3.6" height="19" rx="1.8" fill="#FFFFFF"/>
  <rect x="32.9" y="17" width="3.6" height="10" rx="1.8" fill="#FFFFFF"/>
</svg>
''';

  /// Official Apple Music badge: rose-coral gradient tile + slanted beamed
  /// double-eighth note.
  static const String _appleMusicSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <defs>
    <linearGradient id="am-bg" x1="24" y1="0" x2="24" y2="48" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FA586A"/>
      <stop offset="100%" stop-color="#FA233B"/>
    </linearGradient>
  </defs>
  <rect x="1" y="1" width="46" height="46" rx="12" fill="url(#am-bg)"/>
  <path d="M33.2 11.4L19.4 14.3C18.5 14.5 17.9 15.3 17.9 16.2V29.6C17.1 29.2 16.1 29.0 15.0 29.2C12.9 29.6 11.5 31.4 11.9 33.3C12.3 35.1 14.3 36.2 16.4 35.8C18.4 35.4 19.8 33.8 19.8 31.8V20.5L32.1 17.9V27.2C31.3 26.8 30.3 26.6 29.2 26.8C27.1 27.2 25.7 29.0 26.1 30.9C26.5 32.7 28.5 33.8 30.6 33.4C32.6 33.0 34.0 31.4 34.0 29.4V12.5C34.0 11.8 33.7 11.3 33.2 11.4Z" fill="#FFFFFF"/>
</svg>
''';

  /// Official SoundCloud badge: orange circle + graduated wave bars + cloud
  /// silhouette (matches `assets/icons/soundcloud.svg`).
  static const String _soundCloudSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#FF5500"/>
  <rect x="10" y="25" width="2.5" height="6.5" rx="1.25" fill="#FFFFFF"/>
  <rect x="14" y="22" width="2.5" height="9.5" rx="1.25" fill="#FFFFFF"/>
  <rect x="18" y="19.5" width="2.5" height="12" rx="1.25" fill="#FFFFFF"/>
  <rect x="22" y="21" width="2.5" height="10.5" rx="1.25" fill="#FFFFFF"/>
  <path d="M26 31.5L34.8 31.5A4.4 4.4 0 0 0 35.1 22.8A6.6 6.6 0 0 0 26 17.6Z" fill="#FFFFFF"/>
</svg>
''';

  /// Official Qobuz badge: matte dark emblem + iconic geometric Q vinyl disc
  /// with diagonal tail.
  static const String _qobuzSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="22.5" fill="#101218" stroke="#FFFFFF" stroke-opacity="0.22" stroke-width="1.5"/>
  <circle cx="23.2" cy="23.2" r="12.6" stroke="#FFFFFF" stroke-width="3.6"/>
  <circle cx="23.2" cy="23.2" r="3.4" fill="#FFFFFF"/>
  <path d="M29.8 29.8L36.8 36.8" stroke="#FFFFFF" stroke-width="3.8" stroke-linecap="round"/>
</svg>
''';

  /// Tracklist / M3U badge: emerald rounded square + crisp playlist note lines.
  static const String _tracklistSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <rect x="1" y="1" width="46" height="46" rx="12" fill="#10B981"/>
  <path d="M12 16H29M12 23H25M12 30H21" stroke="#FFFFFF" stroke-width="3" stroke-linecap="round"/>
  <path d="M31.5 29.8V19.6L37.5 18.2V27.6" stroke="#FFFFFF" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="29.4" cy="30.6" r="2.7" fill="#FFFFFF"/>
  <circle cx="35.4" cy="28.6" r="2.7" fill="#FFFFFF"/>
</svg>
''';

  @override
  Widget build(BuildContext context) {
    if (source == PlaylistImportSource.spotify) {
      return SocialProviderGlyph(
        provider: AuthProviderType.spotify,
        size: size,
      );
    }
    final svg = switch (source) {
      PlaylistImportSource.tidal => _tidalSvg,
      PlaylistImportSource.youtubeMusic => _ytMusicSvg,
      PlaylistImportSource.deezer => _deezerSvg,
      PlaylistImportSource.appleMusic => _appleMusicSvg,
      PlaylistImportSource.soundcloud => _soundCloudSvg,
      PlaylistImportSource.qobuz => _qobuzSvg,
      PlaylistImportSource.tracklist => _tracklistSvg,
      PlaylistImportSource.spotify => _tidalSvg,
    };
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
    );
  }
}

/// Compact overlapping stack of authentic brand icons displayed on the
/// "Not on Spotify? Import from Tidal & more" secondary banner button.
class _OtherProvidersMiniIconStack extends StatelessWidget {
  const _OtherProvidersMiniIconStack({required this.ringColor});

  final Color ringColor;

  static const List<PlaylistImportSource> _previewSources =
      <PlaylistImportSource>[
    PlaylistImportSource.tidal,
    PlaylistImportSource.youtubeMusic,
    PlaylistImportSource.appleMusic,
    PlaylistImportSource.deezer,
  ];

  @override
  Widget build(BuildContext context) {
    const double iconSize = 18;
    const double step = 12;
    final totalWidth = iconSize + step * (_previewSources.length - 1) + 4;
    return SizedBox(
      width: totalWidth,
      height: iconSize + 4,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          for (var i = 0; i < _previewSources.length; i++)
            Positioned(
              left: i * step,
              child: Container(
                width: iconSize + 3,
                height: iconSize + 3,
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(
                  color: ringColor,
                  shape: BoxShape.circle,
                ),
                child: ClipOval(
                  child: _PlaylistSourceGlyph(
                    source: _previewSources[i],
                    size: iconSize,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Compact Spotify sync header card rendered inside `Library → Playlists`.
///
/// - When not signed in with Spotify: offers one-tap Spotify OAuth sign-in
///   that immediately syncs every playlist into Skift.
/// - When signed in with Spotify: displays synced playlist/track totals, live
///   sync progress bar, error notice if any, and a manual Sync refresh trigger.
class SpotifySyncBannerCard extends ConsumerWidget {
  const SpotifySyncBannerCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final auth = ref.watch(authProvider);
    final syncState = ref.watch(spotifySyncProvider);
    final isSpotifySignedIn = auth.user?.provider == AuthProviderType.spotify ||
        syncState.isWebSessionConnected;
    final isAuthBusy = auth.isLoading &&
        auth.activeProviderLoading == AuthProviderType.spotify;
    final accent = tokens.monochromeArt ? tokens.accent : _kSpotifyGreen;

    return Container(
      key: const Key('library_spotify_sync_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSpotifySignedIn
              ? accent.withAlpha(tokens.monochromeArt ? 95 : 115)
              : tokens.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.surfaceHigh,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: tokens.border),
                ),
                child: const Center(
                  child: SocialProviderGlyph(
                    provider: AuthProviderType.spotify,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSpotifySignedIn
                          ? 'Spotify Playlists'
                          : 'Connect Spotify',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitleFor(
                        isSpotifySignedIn: isSpotifySignedIn,
                        syncState: syncState,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (!isSpotifySignedIn)
                GestureDetector(
                  key: const Key('library_connect_spotify_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: isAuthBusy || syncState.isSyncing
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(spotifySyncProvider.notifier)
                              .connectAndSyncSpotifyWebSession();
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.monochromeArt
                          ? tokens.pureControl
                          : _kSpotifyGreen,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: isAuthBusy
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: tokens.monochromeArt
                                  ? tokens.onPureControl
                                  : const Color(0xFF09090B),
                            ),
                          )
                        : Text(
                            'Connect',
                            style: context.text.labelMedium?.copyWith(
                              color: tokens.monochromeArt
                                  ? tokens.onPureControl
                                  : const Color(0xFF09090B),
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                  ),
                )
              else
                GestureDetector(
                  key: const Key('library_sync_spotify_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: syncState.isSyncing
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          final notifier =
                              ref.read(spotifySyncProvider.notifier);
                          if (syncState.isWebSessionConnected) {
                            notifier.syncSpotifyWebLibrary();
                          } else {
                            notifier.syncAllPlaylists();
                          }
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surfaceHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (syncState.isSyncing)
                          SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: tokens.ink,
                            ),
                          )
                        else
                          Icon(
                            Icons.sync_rounded,
                            size: 14,
                            color: tokens.ink,
                          ),
                        const SizedBox(width: 5),
                        Text(
                          syncState.isSyncing ? 'Syncing' : 'Sync',
                          style: context.text.labelMedium?.copyWith(
                            color: tokens.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  key: const Key('library_import_spotify_link_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: syncState.isSyncing
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          _openSpotifyLinkImportDialog(context, ref);
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surfaceHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.link_rounded,
                          size: 14,
                          color: tokens.ink,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Import playlist link (no login)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.labelMedium?.copyWith(
                              color: tokens.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Additional option for users not adding via Spotify (Tidal, YTM, Deezer, Apple Music, SoundCloud, Qobuz, M3U)
          GestureDetector(
            key: const Key('library_import_other_providers_button'),
            behavior: HitTestBehavior.opaque,
            onTap: syncState.isSyncing
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    _openOtherProvidersImportDialog(context, ref);
                  },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: tokens.canvas.withAlpha(110),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: tokens.border.withAlpha(175)),
              ),
              child: Row(
                children: [
                  _OtherProvidersMiniIconStack(
                    ringColor: tokens.surface,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSpotifySignedIn
                              ? 'Import from Tidal, Apple Music & more'
                              : 'Not on Spotify? Import from Tidal & more',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.labelMedium?.copyWith(
                            color: tokens.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tidal · YouTube Music · Deezer · Apple Music · SoundCloud · Qobuz · M3U',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: tokens.inkMuted,
                            fontSize: 10.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  TyfsIcon(
                    TyfsIconGlyph.chevronRight,
                    size: 14,
                    color: tokens.inkMuted,
                  ),
                ],
              ),
            ),
          ),
          if (syncState.isSyncing && syncState.totalPlaylistCount > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 3.5,
                value: (syncState.syncedPlaylistCount /
                        syncState.totalPlaylistCount)
                    .clamp(0.05, 1.0),
                backgroundColor: tokens.surfaceHigh,
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ],
          if (syncState.errorMessage != null &&
              syncState.errorMessage!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.danger.withAlpha(24),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: tokens.danger.withAlpha(85)),
              ),
              child: Text(
                syncState.errorMessage!,
                style: context.text.bodySmall?.copyWith(
                  color: tokens.ink,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _subtitleFor({
    required bool isSpotifySignedIn,
    required SpotifySyncState syncState,
  }) {
    if (!isSpotifySignedIn) {
      return 'Sign in with Spotify to sync all your playlists into Skift.';
    }
    if (syncState.isSyncing) {
      return syncState.statusMessage ?? 'Syncing your Spotify playlists...';
    }
    if (syncState.playlists.isNotEmpty) {
      final count = syncState.playlists.length;
      final trackCount = syncState.totalTracks;
      return '$count ${count == 1 ? 'playlist' : 'playlists'} · $trackCount tracks synced';
    }
    return syncState.statusMessage ??
        'Connected · Tap Sync to pull all your Spotify playlists.';
  }

  static Future<void> _openSpotifyLinkImportDialog(
    BuildContext context,
    WidgetRef ref,
  ) {
    return showGeneralDialog<void>(
      context: context,
      transitionBuilder: LibraryInteractions.modalTransition(context),
      barrierDismissible: true,
      barrierLabel: 'Dismiss Spotify link import',
      barrierColor: Colors.black.withAlpha(150),
      transitionDuration: const Duration(milliseconds: 190),
      pageBuilder: (_, __, ___) => const _SpotifyLinkImportDialog(),
    );
  }

  static Future<void> _openOtherProvidersImportDialog(
    BuildContext context,
    WidgetRef ref,
  ) {
    return showGeneralDialog<void>(
      context: context,
      transitionBuilder: LibraryInteractions.modalTransition(context),
      barrierDismissible: true,
      barrierLabel: 'Dismiss multi-provider playlist import',
      barrierColor: Colors.black.withAlpha(155),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => const _MultiProviderPlaylistImportDialog(),
    );
  }
}

class _SpotifyLinkImportDialog extends ConsumerStatefulWidget {
  const _SpotifyLinkImportDialog();

  @override
  ConsumerState<_SpotifyLinkImportDialog> createState() =>
      _SpotifyLinkImportDialogState();
}

class _SpotifyLinkImportDialogState
    extends ConsumerState<_SpotifyLinkImportDialog> {
  final _urlCtrl = TextEditingController();
  bool _submitting = false;
  String? _localError;

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _urlCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _localError = 'Paste one or more Spotify playlist links.');
      return;
    }
    setState(() {
      _submitting = true;
      _localError = null;
    });
    final count =
        await ref.read(spotifySyncProvider.notifier).importPlaylistsByLink(raw);
    if (!mounted) return;
    if (count > 0) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _submitting = false;
        _localError = ref.read(spotifySyncProvider).errorMessage ??
            'Could not import that Spotify playlist link.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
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
              constraints: const BoxConstraints(maxWidth: 380),
              child: Material(
                color: tokens.sheet,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: tokens.border),
                ),
                elevation: 18,
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SocialProviderGlyph(
                            provider: AuthProviderType.spotify,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Import Spotify Playlist',
                              style: context.text.titleMedium?.copyWith(
                                color: tokens.ink,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _submitting
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: tokens.inkMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Paste one or more public Spotify playlist links (open.spotify.com/playlist/... or spotify.link/...). No Spotify login required.',
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.inkMuted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('spotify_link_import_field'),
                        controller: _urlCtrl,
                        minLines: 2,
                        maxLines: 4,
                        enabled: !_submitting,
                        style: context.text.bodyMedium?.copyWith(
                          color: tokens.ink,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          hintText:
                              'https://open.spotify.com/playlist/37i9dQZF1DX...',
                          filled: true,
                          fillColor: tokens.surface,
                          contentPadding: const EdgeInsets.all(12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: tokens.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: tokens.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: tokens.accent),
                          ),
                        ),
                      ),
                      if (_localError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _localError!,
                          style: context.text.bodySmall?.copyWith(
                            color: tokens.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 40,
                        child: GestureDetector(
                          key: const Key('spotify_link_import_submit'),
                          behavior: HitTestBehavior.opaque,
                          onTap: _submitting ? null : _submit,
                          child: Container(
                            decoration: BoxDecoration(
                              color: tokens.monochromeArt
                                  ? tokens.pureControl
                                  : _kSpotifyGreen,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Center(
                              child: _submitting
                                  ? SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: tokens.monochromeArt
                                            ? tokens.onPureControl
                                            : const Color(0xFF09090B),
                                      ),
                                    )
                                  : Text(
                                      'Import playlist',
                                      style: context.text.titleSmall?.copyWith(
                                        color: tokens.monochromeArt
                                            ? tokens.onPureControl
                                            : const Color(0xFF09090B),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MultiProviderPlaylistImportDialog extends ConsumerStatefulWidget {
  const _MultiProviderPlaylistImportDialog();

  @override
  ConsumerState<_MultiProviderPlaylistImportDialog> createState() =>
      _MultiProviderPlaylistImportDialogState();
}

class _MultiProviderPlaylistImportDialogState
    extends ConsumerState<_MultiProviderPlaylistImportDialog> {
  static const List<PlaylistImportSource> _otherProviders =
      <PlaylistImportSource>[
    PlaylistImportSource.tidal,
    PlaylistImportSource.youtubeMusic,
    PlaylistImportSource.deezer,
    PlaylistImportSource.appleMusic,
    PlaylistImportSource.soundcloud,
    PlaylistImportSource.qobuz,
    PlaylistImportSource.tracklist,
  ];

  final _inputCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  PlaylistImportSource? _selectedSource; // null = Auto-detect
  bool _submitting = false;
  String? _localError;

  @override
  void dispose() {
    _inputCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  List<DetectedExternalPlaylistLink> get _detectedLinks =>
      MultiProviderPlaylistImporter.extractAllLinks(_inputCtrl.text);

  bool get _isTracklistMode =>
      _selectedSource == PlaylistImportSource.tracklist ||
      (_selectedSource == null &&
          _detectedLinks.isEmpty &&
          MultiProviderPlaylistImporter.looksLikeTracklist(_inputCtrl.text));

  Future<void> _submit() async {
    final raw = _inputCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _localError = _selectedSource == PlaylistImportSource.tracklist
            ? 'Paste tracks like "Artist - Song Title" or an #EXTM3U playlist.'
            : 'Paste a public playlist link from Tidal, YouTube Music, Deezer, Apple Music, SoundCloud, or Qobuz.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _localError = null;
    });

    final count =
        await ref.read(spotifySyncProvider.notifier).importPlaylistsByLink(
              raw,
              preferredSource: _selectedSource,
              customTitle: _titleCtrl.text.trim(),
            );
    if (!mounted) return;
    if (count > 0) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _submitting = false;
        _localError = ref.read(spotifySyncProvider).errorMessage ??
            'Could not import that playlist. Make sure it is public and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final detected = _detectedLinks;
    final activeSource = _selectedSource ??
        (detected.length == 1
            ? detected.first.source
            : (_isTracklistMode ? PlaylistImportSource.tracklist : null));
    final accent = activeSource != null
        ? _sourceAccentColor(activeSource, tokens.monochromeArt, tokens.accent)
        : (tokens.monochromeArt ? tokens.pureControl : const Color(0xFF22D3EE));

    final hintText = _selectedSource != null
        ? _selectedSource!.hintUrl
        : 'Paste a Tidal, YouTube Music, Deezer, Apple Music, SoundCloud, or Qobuz playlist link (or Artist - Song list)';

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
              constraints: const BoxConstraints(maxWidth: 410),
              child: Material(
                key: const Key('multi_provider_import_dialog'),
                color: tokens.sheet,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: tokens.border),
                ),
                elevation: 20,
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: tokens.surfaceHigh,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: tokens.border),
                            ),
                            child: Center(
                              child: _PlaylistSourceGlyph(
                                source:
                                    activeSource ?? PlaylistImportSource.tidal,
                                size: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Import from Other Services',
                                  style: context.text.titleMedium?.copyWith(
                                    color: tokens.ink,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'No account login required · Public playlists & M3U',
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _submitting
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: tokens.inkMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildProviderChip(
                            context: context,
                            chipKey: const Key('import_provider_chip_auto'),
                            label: 'Auto-detect',
                            selected: _selectedSource == null,
                            accent: tokens.accent,
                            leading: Icon(
                              Icons.auto_awesome_rounded,
                              size: 13,
                              color: _selectedSource == null
                                  ? tokens.ink
                                  : tokens.inkMuted,
                            ),
                            onTap: _submitting
                                ? null
                                : () => setState(() {
                                      _selectedSource = null;
                                      _localError = null;
                                    }),
                          ),
                          for (final provider in _otherProviders)
                            _buildProviderChip(
                              context: context,
                              chipKey: Key(
                                'import_provider_chip_${provider.id}',
                              ),
                              label: provider.label,
                              selected: _selectedSource == provider,
                              accent: _sourceAccentColor(
                                provider,
                                tokens.monochromeArt,
                                tokens.accent,
                              ),
                              leading: _PlaylistSourceGlyph(
                                source: provider,
                                size: 15,
                              ),
                              onTap: _submitting
                                  ? null
                                  : () => setState(() {
                                        _selectedSource = provider;
                                        _localError = null;
                                      }),
                            ),
                        ],
                      ),
                      if (_isTracklistMode) ...[
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('other_provider_playlist_name_field'),
                          controller: _titleCtrl,
                          enabled: !_submitting,
                          style: context.text.bodyMedium?.copyWith(
                            color: tokens.ink,
                            fontSize: 13,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Playlist name (optional)',
                            filled: true,
                            fillColor: tokens.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: tokens.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: tokens.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: accent),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('other_provider_import_field'),
                        controller: _inputCtrl,
                        minLines: _isTracklistMode ? 4 : 2,
                        maxLines: _isTracklistMode ? 7 : 4,
                        enabled: !_submitting,
                        onChanged: (_) => setState(() => _localError = null),
                        style: context.text.bodyMedium?.copyWith(
                          color: tokens.ink,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          hintText: hintText,
                          filled: true,
                          fillColor: tokens.surface,
                          contentPadding: const EdgeInsets.all(12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: tokens.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: tokens.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: accent),
                          ),
                        ),
                      ),
                      if (detected.isNotEmpty || _isTracklistMode) ...[
                        const SizedBox(height: 8),
                        Container(
                          key: const Key('other_provider_detected_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withAlpha(24),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: accent.withAlpha(85)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _PlaylistSourceGlyph(
                                source: detected.isNotEmpty
                                    ? detected.first.source
                                    : PlaylistImportSource.tracklist,
                                size: 13,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  detected.isNotEmpty
                                      ? (detected.length == 1
                                          ? 'Detected: ${detected.first.source.label}'
                                          : 'Detected ${detected.length} playlists (${detected.map((d) => d.source.label).toSet().join(', ')})')
                                      : 'Ready to import pasted tracklist / M3U',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.ink,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_localError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _localError!,
                          style: context.text.bodySmall?.copyWith(
                            color: tokens.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 40,
                        child: GestureDetector(
                          key: const Key('other_provider_import_submit'),
                          behavior: HitTestBehavior.opaque,
                          onTap: _submitting ? null : _submit,
                          child: Container(
                            decoration: BoxDecoration(
                              color: tokens.monochromeArt
                                  ? tokens.pureControl
                                  : accent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Center(
                              child: _submitting
                                  ? SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: tokens.monochromeArt
                                            ? tokens.onPureControl
                                            : const Color(0xFF09090B),
                                      ),
                                    )
                                  : Text(
                                      activeSource != null
                                          ? 'Import from ${activeSource.label}'
                                          : 'Import playlist',
                                      style: context.text.titleSmall?.copyWith(
                                        color: tokens.monochromeArt
                                            ? tokens.onPureControl
                                            : const Color(0xFF09090B),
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
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProviderChip({
    required BuildContext context,
    required Key chipKey,
    required String label,
    required bool selected,
    required Color accent,
    required Widget leading,
    required VoidCallback? onTap,
  }) {
    final tokens = context.tokens;
    return GestureDetector(
      key: chipKey,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent.withAlpha(32) : tokens.surfaceHigh,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? accent.withAlpha(155) : tokens.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 5),
            Text(
              label,
              style: context.text.bodySmall?.copyWith(
                color: selected ? tokens.ink : tokens.inkMuted,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 1-click "Download all songs" bar with live batch progress and quality picker
/// for third-party imported playlists.
class _PlaylistBatchDownloadBar extends ConsumerWidget {
  const _PlaylistBatchDownloadBar({
    required this.playlistId,
    required this.playlistName,
    required this.tracks,
  });

  final String playlistId;
  final String playlistName;
  final List<MediaTrack> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final dlState = ref.watch(musicDownloadProvider);
    final batch = dlState.activeBatchDownload;
    final isThisBatchRunning =
        batch != null && batch.isRunning && batch.playlistId == playlistId;
    final isAnotherBatchRunning =
        batch != null && batch.isRunning && batch.playlistId != playlistId;

    var downloadedCount = 0;
    for (final t in tracks) {
      if (dlState.isDownloaded(t)) downloadedCount++;
    }
    final remainingCount =
        (tracks.length - downloadedCount).clamp(0, tracks.length);
    final allDownloaded = tracks.isNotEmpty && remainingCount == 0;

    if (isThisBatchRunning) {
      return Container(
        key: const Key('spotify_playlist_batch_progress_card'),
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tokens.accent.withAlpha(120)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AnimatedDownloadingIcon(
                  progress: batch.total > 0
                      ? (batch.processed / batch.total).clamp(0.0, 1.0)
                      : null,
                  color: tokens.accent,
                  size: 22,
                  strokeWidth: 2.2,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Downloading ${batch.processed}/${batch.total} · ${batch.preset.badge}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                GestureDetector(
                  key: const Key('spotify_playlist_batch_cancel'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(musicDownloadProvider.notifier)
                        .cancelBatchDownload();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surfaceHigh,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: tokens.ink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (batch.currentTrackTitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                batch.currentTrackTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  color: tokens.inkMuted,
                  fontSize: 11.5,
                ),
              ),
            ],
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: batch.fraction > 0 ? batch.fraction : null,
                minHeight: 4,
                color: tokens.accent,
                backgroundColor: tokens.surfaceHigh,
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      key: const Key('spotify_playlist_download_all'),
      color: allDownloaded ? tokens.surface : tokens.surfaceHigh,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isAnotherBatchRunning
            ? null
            : () async {
                HapticFeedback.selectionClick();
                final chosenPreset =
                    await _PlaylistBatchDownloadQualitySheet.show(
                  context,
                  playlistName: playlistName,
                  totalTracks: tracks.length,
                  remainingTracks: remainingCount,
                );
                if (chosenPreset == null) return;
                unawaited(
                  ref
                      .read(musicDownloadProvider.notifier)
                      .downloadPlaylistBatch(
                        playlistId: playlistId,
                        playlistName: playlistName,
                        tracks: tracks,
                        preset: chosenPreset,
                      ),
                );
              },
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color:
                  allDownloaded ? tokens.accent.withAlpha(110) : tokens.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                allDownloaded
                    ? Icons.download_done_rounded
                    : Icons.download_for_offline_rounded,
                size: 18,
                color: allDownloaded ? tokens.accent : tokens.ink,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  isAnotherBatchRunning
                      ? 'Another playlist download is running...'
                      : allDownloaded
                          ? 'All ${tracks.length} songs downloaded'
                          : downloadedCount > 0
                              ? 'Download remaining ($remainingCount/${tracks.length} songs)'
                              : 'Download all (${tracks.length} songs)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: isAnotherBatchRunning ? tokens.inkMuted : tokens.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              if (!isAnotherBatchRunning)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Text(
                    allDownloaded ? 'OFFLINE' : 'QUALITY',
                    style: SkiftTheme.mono(
                      color: allDownloaded ? tokens.accent : tokens.inkMuted,
                      size: 9.5,
                      weight: FontWeight.w800,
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

/// Quality picker sheet for 1-click third-party playlist downloads:
/// - Highest YTM Audio (Default, Recommended)
/// - Data Saving (Medium OPUS ~68k+)
class _PlaylistBatchDownloadQualitySheet extends StatefulWidget {
  const _PlaylistBatchDownloadQualitySheet({
    required this.playlistName,
    required this.totalTracks,
    required this.remainingTracks,
  });

  final String playlistName;
  final int totalTracks;
  final int remainingTracks;

  static Future<BatchDownloadQualityPreset?> show(
    BuildContext context, {
    required String playlistName,
    required int totalTracks,
    required int remainingTracks,
  }) {
    return showSkiftGlassFeatureModal<BatchDownloadQualityPreset>(
      context,
      barrierLabel: 'Dismiss Download Playlist',
      builder: (_) => _PlaylistBatchDownloadQualitySheet(
        playlistName: playlistName,
        totalTracks: totalTracks,
        remainingTracks: remainingTracks,
      ),
    );
  }

  @override
  State<_PlaylistBatchDownloadQualitySheet> createState() =>
      _PlaylistBatchDownloadQualitySheetState();
}

class _PlaylistBatchDownloadQualitySheetState
    extends State<_PlaylistBatchDownloadQualitySheet> {
  BatchDownloadQualityPreset _selected = BatchDownloadQualityPreset.ytmHighest;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final targetCount = widget.remainingTracks > 0
        ? widget.remainingTracks
        : widget.totalTracks;

    return SkiftGlassFeatureModal(
      key: const Key('playlist_batch_download_quality_sheet'),
      title: 'Download Playlist',
      subtitle:
          '${widget.playlistName} · $targetCount ${targetCount == 1 ? 'song' : 'songs'} via YouTube Music',
      doneLabel: 'Cancel',
      children: [
        for (final preset in BatchDownloadQualityPreset.values) ...[
          _BatchPresetOptionTile(
            key: Key('batch_quality_option_${preset.id}'),
            preset: preset,
            selected: _selected == preset,
            tokens: tokens,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _selected = preset);
            },
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 6),
        Material(
          key: const Key('batch_quality_confirm_download'),
          color: tokens.accent,
          borderRadius: BorderRadius.circular(13),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.mediumImpact();
              Navigator.of(context).pop(_selected);
            },
            child: SizedBox(
              height: 46,
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.download_rounded,
                    size: 19,
                    color: tokens.onAccent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Download $targetCount ${targetCount == 1 ? 'Song' : 'Songs'}',
                    style: TextStyle(
                      color: tokens.onAccent,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BatchPresetOptionTile extends StatelessWidget {
  const _BatchPresetOptionTile({
    required this.preset,
    required this.selected,
    required this.tokens,
    required this.onTap,
    super.key,
  });

  final BatchDownloadQualityPreset preset;
  final bool selected;
  final SkiftThemeTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    return Material(
      color: selected ? tokens.accent.withAlpha(24) : softFill,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? tokens.accent : line,
              width: selected ? 1.2 : 0.75,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 19,
                  color: selected ? tokens.accent : muted,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            preset.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.8,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? tokens.accent.withAlpha(32)
                                : softFill,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: selected
                                  ? tokens.accent.withAlpha(110)
                                  : line,
                              width: 0.7,
                            ),
                          ),
                          child: Text(
                            preset.badge,
                            style: SkiftTheme.mono(
                              color: selected ? tokens.accent : muted,
                              size: 9.2,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3.5),
                    Text(
                      preset.subtitle,
                      style: context.text.bodySmall?.copyWith(
                        color: muted,
                        fontSize: 11.8,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive tile for an individual synced or imported external playlist
/// inside Library (Spotify, Tidal, YouTube Music, Deezer, Apple Music,
/// SoundCloud, Qobuz, or M3U/Tracklist).
///
/// Tapping anywhere on the tile opens [SpotifyPlaylistDetailPage] so the user
/// can inspect all tracks before choosing what to play.
class SpotifyPlaylistTile extends StatelessWidget {
  const SpotifyPlaylistTile({
    super.key,
    required this.playlist,
    required this.onOpen,
    this.onMenu,
  });

  final SpotifySyncedPlaylist playlist;
  final VoidCallback onOpen;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final accent =
        _sourceAccentColor(playlist.source, tokens.monochromeArt, tokens.accent);

    return GestureDetector(
      key: Key('spotify_playlist_tile_${playlist.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tokens.border),
        ),
        child: Row(
          children: [
            if (playlist.imageUrl.isNotEmpty)
              TrackArtwork(
                imageUrl: playlist.imageUrl,
                seed: playlist.id.hashCode.abs(),
                size: 52,
                radius: 13,
              )
            else
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accent.withAlpha(26),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: accent.withAlpha(85)),
                ),
                child: Center(
                  child: _PlaylistSourceGlyph(
                    source: playlist.source,
                    size: 24,
                  ),
                ),
              ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (playlist.isPinned) ...[
                        Icon(
                          Icons.push_pin_rounded,
                          size: 13,
                          color: accent,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          playlist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: tokens.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      _PlaylistSourceGlyph(
                        source: playlist.source,
                        size: 12,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          playlist.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: tokens.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (onMenu != null && !playlist.isLikedSongsCollection) ...[
              GestureDetector(
                key: Key('spotify_playlist_menu_${playlist.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onMenu?.call();
                },
                child: SizedBox(
                  width: 32,
                  height: 34,
                  child: Center(
                    child: Icon(
                      Icons.more_horiz_rounded,
                      size: 19,
                      color: tokens.inkMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Container(
              key: Key('spotify_playlist_open_${playlist.id}'),
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tokens.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.border),
              ),
              child: Center(
                child: TyfsIcon(
                  TyfsIconGlyph.chevronRight,
                  size: 15,
                  color: tokens.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen view for browsing, editing, filtering, shuffling, and playing
/// all tracks inside a synced or imported playlist.
class SpotifyPlaylistDetailPage extends ConsumerStatefulWidget {
  const SpotifyPlaylistDetailPage({
    super.key,
    required this.playlist,
    this.startReordering = false,
  });

  final SpotifySyncedPlaylist playlist;
  final bool startReordering;

  static Future<void> open(
    BuildContext context,
    SpotifySyncedPlaylist playlist, {
    bool startReordering = false,
  }) {
    Widget buildPage(BuildContext context) => SpotifyPlaylistDetailPage(
          playlist: playlist,
          startReordering: startReordering,
        );
    return Navigator.of(context).push<void>(
      LibraryInteractions.route(
            context,
            (context, _, __) => buildPage(context),
          ) ??
          MaterialPageRoute<void>(builder: buildPage),
    );
  }

  @override
  ConsumerState<SpotifyPlaylistDetailPage> createState() =>
      _SpotifyPlaylistDetailPageState();
}

class _SpotifyPlaylistDetailPageState
    extends ConsumerState<SpotifyPlaylistDetailPage> {
  final _filterCtrl = TextEditingController();
  late bool _reordering;

  @override
  void initState() {
    super.initState();
    _reordering =
        widget.startReordering && !widget.playlist.isLikedSongsCollection;
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _editDetails(SpotifySyncedPlaylist playlist) async {
    final result = await showPlaylistDetailsDialog(
      context,
      title: 'Edit playlist',
      initialName: playlist.name,
      initialDescription: playlist.description,
    );
    if (result == null) return;
    await ref.read(spotifySyncProvider.notifier).updatePlaylistDetails(
          playlist.id,
          name: result.name,
          description: result.description,
        );
  }

  Future<void> _openPlaylistMenu(SpotifySyncedPlaylist playlist) {
    final ctrl = ref.read(spotifySyncProvider.notifier);
    return showPlaylistActionMenu(
      context,
      ref: ref,
      playlistId: playlist.id,
      title: playlist.name,
      tracks: playlist.tracks,
      isCustom: false,
      isPinned: playlist.isPinned,
      onTogglePin: () => ctrl.togglePinPlaylist(playlist.id),
      onRename: (nextName) => ctrl.renamePlaylist(playlist.id, nextName),
      onEditDetails: () => _editDetails(playlist),
      onRequestReorder: () => setState(() => _reordering = true),
      onDeletePlaylist: () => ctrl.removePlaylist(playlist.id),
      onDeleted: () {
        if (mounted) Navigator.of(context).pop();
      },
    );
  }

  void _openTrackSheet(
    BuildContext context,
    SpotifySyncedPlaylist playlist,
    MediaTrack track,
  ) {
    final audioCtrl = ref.read(audioControllerProvider.notifier);
    showSkiftFloatingMoreModal<void>(
      context,
      barrierLabel: 'Track options',
      builder: (sheetCtx) {
        final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
        final ink = isDark ? Colors.white : const Color(0xFF0E1015);
        final subInk =
            isDark ? Colors.white.withAlpha(156) : const Color(0xFF5A6070);
        return SkiftFloatingMoreModal(
          maxWidth: 288,
          header: Row(
            children: [
              TrackArtwork(
                imageUrl: track.artworkUrl,
                localPath: track.localCoverPath,
                seed: track.accentSeed,
                size: 40,
                radius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.musicTitle(track.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sheetCtx.text.titleSmall?.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.8,
                      ),
                    ),
                    Text(
                      context.musicArtist(track.artist),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sheetCtx.text.bodySmall?.copyWith(
                        color: subInk,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          children: [
            SkiftFloatingMoreItem(
              icon: Icons.playlist_play_rounded,
              classicSvg: ClassicSettingsIcons.playNextList,
              label: 'Play next',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                audioCtrl.playNext(track);
              },
            ),
            SkiftFloatingMoreItem(
              icon: Icons.queue_music_rounded,
              classicSvg: ClassicSettingsIcons.addToQueueList,
              label: 'Add to queue',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                audioCtrl.addToQueue(track);
              },
            ),
            if (!playlist.isLikedSongsCollection) ...[
              const SkiftFloatingMoreDivider(),
              SkiftFloatingMoreItem(
                key: Key('spotify_track_remove_action_${track.id}'),
                icon: Icons.remove_circle_outline_rounded,
                classicSvg: ClassicSettingsIcons.removeCircle,
                destructive: true,
                label: 'Remove from playlist',
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  unawaited(
                    ref
                        .read(spotifySyncProvider.notifier)
                        .removeTrackFromPlaylist(playlist.id, track.id),
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isAppleX = tokens.isAppleX;
    final syncState = ref.watch(spotifySyncProvider);
    final playbackSnap = watchCollectionPlayback(ref);
    final currentTrackId = playbackSnap.track?.id;
    final isPlaying = playbackSnap.isPlaying;
    final favoriteIds = ref.watch(favoriteTrackIdsProvider);

    // Pull latest synced/edited copy of this playlist if updated while open.
    final playlist = syncState.playlists.firstWhere(
      (p) => p.id == widget.playlist.id,
      orElse: () => widget.playlist,
    );

    final query = _filterCtrl.text.trim().toLowerCase();
    final visibleTracks = query.isEmpty
        ? playlist.tracks
        : playlist.tracks
            .where(
              (t) =>
                  t.title.toLowerCase().contains(query) ||
                  t.artist.toLowerCase().contains(query) ||
                  t.album.toLowerCase().contains(query),
            )
            .toList(growable: false);

    final cover = collectionCover(
      playlist.tracks,
      current: isAppleX ? playbackSnap.track : null,
      fallback: playlist.imageUrl.trim().isEmpty
          ? null
          : MediaTrack(
              id: playlist.id,
              title: playlist.name,
              artist: playlist.ownerName,
              provider: TrackProvider.server,
              artworkUrl: playlist.imageUrl,
              accentSeed: playlist.id.hashCode.abs(),
            ),
    );
    final canRefresh = !playlist.isLikedSongsCollection &&
        (playlist.sourceUrl.trim().isNotEmpty ||
            (playlist.source == PlaylistImportSource.spotify &&
                playlist.id.length == 22));
    if (_reordering && !playlist.isLikedSongsCollection) {
      final reorderTracks = playlist.tracks;
      return Scaffold(
        key: Key('spotify_playlist_detail_${playlist.id}'),
        backgroundColor: tokens.canvas,
        body: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  const BackButton(key: Key('spotify_playlist_detail_back')),
                  const Expanded(child: Text('Reorder songs')),
                  TextButton(
                    key: const Key('imported_playlist_reorder_done'),
                    onPressed: () => setState(() => _reordering = false),
                    child: const Text('Done'),
                  ),
                  const SizedBox(width: 12),
                ],
              ),
              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                  itemCount: reorderTracks.length,
                  onReorderItem: (oldIdx, newIdx) {
                    unawaited(
                      ref
                          .read(spotifySyncProvider.notifier)
                          .reorderTracks(playlist.id, oldIdx, newIdx),
                    );
                  },
                  itemBuilder: (ctx, idx) {
                    final track = reorderTracks[idx];
                    final isCurrent = currentTrackId == track.id;
                    return Container(
                      key: ValueKey('sp_reorder_${track.id}_$idx'),
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent ? tokens.surfaceHigh : tokens.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isCurrent
                              ? tokens.accent.withAlpha(140)
                              : tokens.border.withAlpha(155),
                        ),
                      ),
                      child: Row(
                        children: [
                          TrackArtwork(
                            imageUrl: track.artworkUrl,
                            localPath: track.localCoverPath,
                            seed: track.accentSeed,
                            size: 44,
                            radius: 10,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.musicTitle(track.title),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color:
                                        isCurrent ? tokens.accent : tokens.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  context.musicArtist(track.artist),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: Key('spotify_track_remove_${track.id}'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.remove_circle_outline_rounded,
                              color: Color(0xFFFF6B81),
                              size: 20,
                            ),
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              unawaited(
                                ref
                                    .read(spotifySyncProvider.notifier)
                                    .removeTrackFromPlaylist(
                                      playlist.id,
                                      track.id,
                                    ),
                              );
                            },
                          ),
                          ReorderableDragStartListener(
                            index: idx,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                Icons.drag_handle_rounded,
                                color: tokens.inkMuted,
                                size: 22,
                              ),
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
      );
    }
    final heroSubtitle = playlist.ownerName.trim().isEmpty
        ? playlist.source.label
        : playlist.ownerName;
    final mixedArtists = isAppleX
        ? appleXHasMixedArtists(visibleTracks, headerArtist: heroSubtitle)
        : false;

    Future<void> sharePlaylist() async {
      if (visibleTracks.isEmpty) return;
      HapticFeedback.selectionClick();
      final buffer = StringBuffer('${playlist.name}\n');
      for (var i = 0; i < visibleTracks.length; i++) {
        final t = visibleTracks[i];
        buffer.writeln('${i + 1}. ${t.title} — ${t.artist}');
      }
      await Clipboard.setData(ClipboardData(text: buffer.toString().trim()));
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Copied "${playlist.name}" tracklist'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    void addAllToQueue() {
      if (visibleTracks.isEmpty) return;
      HapticFeedback.selectionClick();
      final added = ref
          .read(audioControllerProvider.notifier)
          .addAllToQueue(visibleTracks);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Added $added tracks to queue'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    return Scaffold(
      key: Key('spotify_playlist_detail_${playlist.id}'),
      backgroundColor: tokens.canvas,
      body: CollectionFrame(
        backKey: const Key('spotify_playlist_detail_back'),
        coverTrack: cover,
        actions: [
          if (isAppleX && visibleTracks.isNotEmpty)
            CollectionAction(
              key: const Key('imported_playlist_share_button'),
              label: 'Share playlist',
              icon: Icons.share_rounded,
              onPressed: visibleTracks.isEmpty ? null : sharePlaylist,
            ),
          if (canRefresh && !isAppleX)
            CollectionAction(
              key: const Key('imported_playlist_refresh_button'),
              label: 'Refresh playlist',
              busy: syncState.isSyncing,
              icon: Icons.refresh_rounded,
              onPressed: () async {
                HapticFeedback.selectionClick();
                await ref
                    .read(spotifySyncProvider.notifier)
                    .refreshPlaylist(playlist);
              },
            ),
          if (!playlist.isLikedSongsCollection)
            CollectionAction(
              key: const Key('imported_playlist_more_button'),
              label: 'Playlist options',
              icon: isAppleX
                  ? Icons.more_vert_rounded
                  : Icons.more_horiz_rounded,
              onPressed: () {
                HapticFeedback.selectionClick();
                _openPlaylistMenu(playlist);
              },
            ),
        ],
        child: CustomScrollView(
          physics: SkiftScrollPhysics.vertical,
          slivers: [
            if (!isAppleX || playlist.tracks.isNotEmpty)
              SliverToBoxAdapter(
                child: CollectionHero(
                  editKey: const Key('imported_playlist_edit_header'),
                  onEdit: playlist.isLikedSongsCollection
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          _editDetails(playlist);
                        },
                  title: playlist.name,
                  pinned: playlist.isPinned,
                  subtitle: heroSubtitle,
                  metadata: isAppleX
                      ? [
                          if (playlist.ownerName.trim().isNotEmpty)
                            playlist.source.label,
                          '${playlist.effectiveTrackCount} ${playlist.effectiveTrackCount == 1 ? 'Song' : 'Songs'}',
                        ].join(' • ')
                      : [
                          if (playlist.ownerName.trim().isNotEmpty)
                            playlist.source.label.toUpperCase(),
                          '${playlist.effectiveTrackCount} ${playlist.effectiveTrackCount == 1 ? 'TRACK' : 'TRACKS'}',
                        ].join(' · '),
                  description: playlist.description,
                  cover: cover,
                  tracks: playlist.tracks,
                  reduceMotion: ref
                      .watch(appSettingsProvider.select((s) => s.reduceMotion)),
                  playKey: const Key('spotify_playlist_play_all'),
                  shuffleKey: const Key('spotify_playlist_shuffle'),
                  onPlay: visibleTracks.isEmpty
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          ref.read(audioControllerProvider.notifier).playTrack(
                                visibleTracks.first,
                                queue: visibleTracks,
                              );
                        },
                  onShuffle: visibleTracks.isEmpty
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          final shuffled = [...visibleTracks]..shuffle();
                          ref
                              .read(audioControllerProvider.notifier)
                              .playTrack(shuffled.first, queue: shuffled);
                        },
                  secondaryActionIcon: Icons.add_rounded,
                  secondaryActionLabel: 'Add playlist to queue',
                  onSecondaryAction:
                      visibleTracks.isEmpty ? null : addAllToQueue,
                ),
              ),
            if (!isAppleX)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Column(
                    children: [
                      if (visibleTracks.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _PlaylistBatchDownloadBar(
                          playlistId: playlist.id,
                          playlistName: playlist.name,
                          tracks: visibleTracks,
                        ),
                        OfflineCheckButton(
                          title: playlist.name,
                          tracks: visibleTracks,
                        ),
                      ],
                      if (playlist.tracks.length > 6) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _filterCtrl,
                          onChanged: (_) => setState(() {}),
                          style: context.text.bodyMedium?.copyWith(
                            color: tokens.ink,
                            fontSize: 13.5,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Filter songs in ${playlist.name}...',
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 18,
                              color: tokens.inkMuted,
                            ),
                            filled: true,
                            fillColor: tokens.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: tokens.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: tokens.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: tokens.accent),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (isAppleX && playlist.tracks.isEmpty)
              AppleXEmptyCollection(
                glyph: LibraryGlyph.playlists,
                title: playlist.name,
                message: syncState.isSyncing
                    ? 'Syncing playlists…'
                    : 'This ${playlist.source.label} playlist has no playable songs.',
                busy: syncState.isSyncing,
                actionLabel: 'Refresh Playlist',
                actionIcon: Icons.refresh_rounded,
                onAction: canRefresh
                    ? () => ref
                        .read(spotifySyncProvider.notifier)
                        .refreshPlaylist(playlist)
                    : null,
              )
            else if (visibleTracks.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  child: Center(
                    child: Text(
                      playlist.tracks.isEmpty
                          ? 'This ${playlist.source.label} playlist has no playable tracks.'
                          : 'No tracks match your filter.',
                      style: context.text.bodyMedium?.copyWith(
                        color: isAppleX
                            ? Colors.white.withAlpha(176)
                            : tokens.inkMuted,
                      ),
                    ),
                  ),
                ),
              )
            else if (isAppleX)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  0,
                  0,
                  0,
                  176 + MediaQuery.paddingOf(context).bottom,
                ),
                sliver: SliverList.builder(
                  itemCount: visibleTracks.length,
                  itemBuilder: (ctx, idx) {
                    final track = visibleTracks[idx];
                    final isCurrent = currentTrackId == track.id;
                    final isLiked = favoriteIds.contains(track.id);
                    return AppleXTrackRow(
                      key: Key('spotify_track_row_${track.id}'),
                      track: track,
                      index: idx,
                      isActive: isCurrent,
                      isPlaying: isPlaying,
                      showIndicatorDot: isLiked,
                      showArtistSubtitle: mixedArtists,
                      showTopDivider: idx == 0,
                      moreKey: Key('spotify_track_more_${track.id}'),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(audioControllerProvider.notifier).playTrack(
                              track,
                              queue: visibleTracks,
                            );
                      },
                      onMore: () {
                        HapticFeedback.selectionClick();
                        _openTrackSheet(context, playlist, track);
                      },
                    );
                  },
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                sliver: SliverList.separated(
                  itemCount: visibleTracks.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) {
                    final track = visibleTracks[idx];
                    final isCurrent = currentTrackId == track.id;
                    final isLiked = favoriteIds.contains(track.id);
                    return GestureDetector(
                      key: Key('spotify_track_row_${track.id}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(audioControllerProvider.notifier).playTrack(
                              track,
                              queue: visibleTracks,
                            );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color:
                              isCurrent ? tokens.surfaceHigh : tokens.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isCurrent
                                ? tokens.accent.withAlpha(140)
                                : tokens.border.withAlpha(155),
                          ),
                        ),
                        child: Row(
                          children: [
                            TrackArtwork(
                              imageUrl: track.artworkUrl,
                              localPath: track.localCoverPath,
                              seed: track.accentSeed,
                              size: 46,
                              radius: 10,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.musicTitle(track.title),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: isCurrent
                                          ? tokens.accent
                                          : tokens.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    track.album.isNotEmpty
                                        ? '${context.musicArtist(track.artist)} · ${track.album}'
                                        : context.musicArtist(track.artist),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      color: tokens.inkMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              track.formattedDuration,
                              style: SkiftTheme.mono(
                                color: tokens.inkMuted,
                                size: 10.5,
                              ),
                            ),
                            const SizedBox(width: 4),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                final next = {...favoriteIds};
                                if (isLiked) {
                                  next.remove(track.id);
                                } else {
                                  next.add(track.id);
                                }
                                ref
                                    .read(favoriteTrackIdsProvider.notifier)
                                    .state = next;
                                ref
                                    .read(listeningTasteProvider.notifier)
                                    .toggleLikedTrack(track, !isLiked);
                              },
                              child: SizedBox(
                                width: 32,
                                height: 32,
                                child: Center(
                                  child: TyfsIcon(
                                    isLiked
                                        ? TyfsIconGlyph.heartFilled
                                        : TyfsIconGlyph.heart,
                                    size: 16,
                                    color: isLiked
                                        ? tokens.accent
                                        : tokens.inkMuted,
                                  ),
                                ),
                              ),
                            ),
                            GestureDetector(
                              key: Key('spotify_track_more_${track.id}'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _openTrackSheet(context, playlist, track);
                              },
                              child: SizedBox(
                                width: 28,
                                height: 32,
                                child: Center(
                                  child: Icon(
                                    Icons.more_vert_rounded,
                                    size: 17,
                                    color: tokens.inkMuted,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
