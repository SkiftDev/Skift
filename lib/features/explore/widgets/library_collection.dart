import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../../core/models/media_track.dart';
import '../../../core/models/music_style.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/animated_playing_bars.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../core/providers/skift_providers.dart' show LibraryTab;
import '../../../shared/widgets/source_badge.dart';
import '../../search/song_catalog.dart';
import '../../search/ytm_search_screen.dart';
import 'library_artwork.dart';
import 'library_icon.dart';
import 'library_motion.dart';
import 'collection_hero.dart';
import 'playlist_detail_page.dart';
import 'spotify_playlists_section.dart';

class LibraryCollectionHeader extends StatelessWidget {
  const LibraryCollectionHeader({
    super.key,
    required this.section,
    required this.reduceMotion,
    required this.tracks,
    required this.visible,
    required this.onPlay,
    required this.onShuffle,
    this.cover,
    this.playlistCount = 0,
    this.minx = false,
  });
  final LibraryTab section;
  final MediaTrack? cover;
  final bool reduceMotion;
  final int playlistCount;
  final List<MediaTrack> tracks;
  final List<MediaTrack> visible;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;
  final bool minx;

  String get _summary {
    if (section == LibraryTab.playlists) {
      return '$playlistCount ${playlistCount == 1 ? 'playlist' : 'playlists'}';
    }
    final count = visible.length;
    final unit = section == LibraryTab.radio ? 'station' : 'song';
    if (count != tracks.length) return '$count of ${tracks.length} ${unit}s';
    final text = '$count $unit${count == 1 ? '' : 's'}';
    if (section == LibraryTab.radio) return text;
    final seconds = tracks.fold<int>(0, (sum, t) => sum + t.durationSec);
    final minutes = (seconds / 60).round();
    return [
      text,
      if (minutes >= 60) '${minutes ~/ 60} hr',
      if (minutes % 60 != 0) '${minutes % 60} min',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final playlists = section == LibraryTab.playlists;
    if (playlists) {
      return PlaylistsPlainHeader(
        playlistCount: playlistCount,
      );
    }
    final description = switch (section) {
      LibraryTab.downloads => 'Saved on this device, ready to play offline.',
      LibraryTab.liked => 'Your favorite songs in one place.',
      LibraryTab.device => 'Music from your local folders.',
      LibraryTab.radio => 'Your saved stations, live on air.',
      LibraryTab.ytmusic => 'Songs saved from YouTube Music.',
      LibraryTab.soundcloud => 'Tracks and mixes saved from SoundCloud.',
      LibraryTab.playlists => '',
    };
    final artists = playlists || section == LibraryTab.radio
        ? ''
        : collectionArtists(tracks);
    final showDescription = !playlists && tracks.isNotEmpty;
    final isAppleX = context.tokens.isAppleX;
    return CollectionHero(
        title: section.title,
        glyph: section.glyph,
        cover: cover,
        subtitle: 'Skift Library',
        metadata: isAppleX
            ? _summary.replaceAll(' · ', ' • ')
            : (visible.length == tracks.length || playlists
                ? _summary.toUpperCase()
                : _summary),
        description: showDescription
            ? [description, if (artists.isNotEmpty) artists].join(' ')
            : '',
        tracks: playlists ? const [] : tracks,
        reduceMotion: reduceMotion,
        showPlayback: tracks.isNotEmpty && !playlists,
        playKey: Key(
          minx ? 'minx_lib_section_play_btn' : 'library_section_play_all_btn',
        ),
        shuffleKey: Key(
          minx ? 'minx_lib_section_shuffle_btn' : 'library_section_shuffle_btn',
        ),
        onPlay: visible.isEmpty ? null : onPlay,
        onShuffle: visible.isEmpty ? null : onShuffle,
    );
  }
}

class LibraryPlaybackActions extends StatelessWidget {
  const LibraryPlaybackActions({
    super.key,
    this.minx = false,
    required this.onPlay,
    required this.onShuffle,
  });
  final bool minx;

  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;

  @override
  Widget build(BuildContext context) {
    final prefix = minx ? 'minx_lib' : 'classic_lib';
    final style = collectionActionStyle(
      minHeight: 48,
      fontSize: 16,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
    );
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            key: Key('${prefix}_hub_play_btn'),
            style: style,
            onPressed: onPlay,
            icon: const Icon(CupertinoIcons.play_fill, size: 16),
            label: const Text(
              'Play Recent',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: FilledButton.icon(
            key: Key('${prefix}_hub_shuffle_btn'),
            style: style,
            onPressed: onShuffle,
            icon: const Icon(CupertinoIcons.shuffle, size: 19),
            label: const Text(
              'Shuffle All',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}

class CollectionTrackRow extends StatelessWidget {
  const CollectionTrackRow({
    super.key,
    required this.track,
    this.badge = '',
    this.showProvider = false,
    required this.current,
    required this.playing,
    required this.onTap,
    required this.onMore,
    required this.divider,
    this.liked = false,
    this.onLike,
    this.onLongPress,
    this.loading = false,
    this.selected,
    this.fileSize,
    this.edited = false,
    required this.device,
  });
  final MediaTrack track;
  final String badge;
  final bool showProvider;
  final bool current, playing, liked, loading, edited, divider, device;
  final String? fileSize;
  final bool? selected;
  final VoidCallback onTap, onMore;
  final VoidCallback? onLike, onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isAppleX = tokens.isAppleX;
    final tint = libraryAccent(context);
    final artist = context.musicArtist(track.artist);
    final sub =
        device && track.album.isNotEmpty ? '$artist · ${track.album}' : artist;
    final titleInk = isAppleX ? Colors.white : tokens.ink;
    final mutedInk = isAppleX ? Colors.white.withAlpha(158) : tokens.inkMuted;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: isAppleX ? 9 : 7),
            child: Row(
              children: [
                if (selected != null) ...[
                  Icon(
                    selected!
                        ? CupertinoIcons.check_mark_circled_solid
                        : CupertinoIcons.circle,
                    color: selected! ? tint : mutedInk,
                    size: 23,
                  ),
                  const SizedBox(width: 10),
                ],
                Stack(
                  alignment: Alignment.center,
                  children: [
                    TrackArtwork(
                      imageUrl: track.artworkUrl,
                      localPath: track.localCoverPath,
                      seed: track.accentSeed,
                      size: 42,
                      radius: isAppleX ? 8 : 6,
                      deviceCover: device,
                      isLoadingCover: loading,
                    ),
                    if (current)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: playing
                              ? const AnimatedPlayingBars(
                                  color: Colors.white,
                                  width: 18,
                                  height: 16,
                                )
                              : const Icon(
                                  CupertinoIcons.pause_fill,
                                  size: 17,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                  ],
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
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.2,
                          color: current
                              ? (isAppleX ? SkiftPalette.brandCream : tint)
                              : titleInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (showProvider) ...[
                            ColorFiltered(
                              colorFilter: TrackArtwork.monochromeFilter,
                              child: SourceBadge(
                                provider: track.provider,
                                compact: true,
                                useIcon: true,
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Expanded(
                            child: Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: mutedInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (device && (fileSize != null || edited))
                        Text(
                          [
                            badge,
                            if (fileSize != null) fileSize!,
                            if (edited) 'Edited',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: mutedInk),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                Column(
                  children: [
                    if (!track.isLive && track.durationSec > 0)
                      Text(
                        track.formattedDuration,
                        style: TextStyle(fontSize: 12, color: mutedInk),
                      ),
                    if (badge.isNotEmpty &&
                        (!device || (fileSize == null && !edited)))
                      Text(
                        badge,
                        style: TextStyle(
                          color: tint,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
                if (selected == null) ...[
                  if (onLike != null)
                    IconButton(
                      tooltip: liked ? 'Unlike track' : 'Like track',
                      onPressed: onLike,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints.tightFor(width: 40, height: 44),
                      icon: Icon(
                        liked
                            ? CupertinoIcons.heart_fill
                            : CupertinoIcons.heart,
                        color: liked
                            ? (isAppleX
                                ? SkiftPalette.brandCream
                                : libraryAccent(context))
                            : mutedInk,
                        size: 20,
                      ),
                    ),
                  IconButton(
                    key: Key('library_track_more_${track.id}'),
                    tooltip: 'Track options',
                    onPressed: onMore,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 36, height: 44),
                    icon: Icon(
                      isAppleX
                          ? Icons.more_vert_rounded
                          : CupertinoIcons.ellipsis,
                      color: isAppleX ? Colors.white.withAlpha(190) : titleInk,
                      size: isAppleX ? 19.5 : 21,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (divider)
          Divider(
            height: 1,
            thickness: .65,
            indent: isAppleX ? 0 : (selected == null ? 54 : 87),
            color: isAppleX
                ? Colors.white.withAlpha(34)
                : tokens.ink.withAlpha(30),
          ),
      ],
    );
  }
}

bool isStreamingSection(LibraryTab section) =>
    section == LibraryTab.ytmusic || section == LibraryTab.soundcloud;

class SourceSearchButton extends StatelessWidget {
  const SourceSearchButton(this.section, {super.key});
  final LibraryTab section;

  @override
  Widget build(BuildContext context) {
    final youtube = section == LibraryTab.ytmusic;
    return CollectionAction(
      key: Key('library_search_${section.name}'),
      label: youtube ? 'Search YouTube Music' : 'Search SoundCloud',
      icon: Icons.search_rounded,
      onPressed: () => YtmSearchScreen.open(
        context,
        initialSource: youtube ? SongSource.youtube : SongSource.soundCloud,
      ),
    );
  }
}

/// Unified translucent glass empty-state card shared across every Library
/// section, Downloads, Device Files, and empty Playlist Detail views.
class CollectionEmptyCard extends StatelessWidget {
  const CollectionEmptyCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.primaryLabel,
    this.primaryIcon,
    this.primaryKey,
    this.onPrimary,
    this.secondaryLabel,
    this.secondaryIcon,
    this.secondaryKey,
    this.onSecondary,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? primaryLabel;
  final IconData? primaryIcon;
  final Key? primaryKey;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final IconData? secondaryIcon;
  final Key? secondaryKey;
  final VoidCallback? onSecondary;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceFill =
        isDark ? Colors.white.withAlpha(12) : Colors.white.withAlpha(182);
    final borderColor =
        isDark ? Colors.white.withAlpha(26) : tokens.border;
    final badgeFill =
        isDark ? Colors.white.withAlpha(18) : tokens.ink.withAlpha(12);
    final badgeBorder =
        isDark ? Colors.white.withAlpha(36) : tokens.border;
    final titleColor = isDark ? Colors.white : tokens.ink;
    final subtitleColor =
        isDark ? Colors.white.withAlpha(170) : tokens.inkMuted;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: surfaceFill,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: borderColor, width: 0.8),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: badgeFill,
                      border: Border.all(color: badgeBorder, width: 0.8),
                    ),
                    child: Icon(
                      icon,
                      size: 24,
                      color: isDark ? Colors.white.withAlpha(235) : tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 276),
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: subtitleColor,
                      ),
                    ),
                  ),
                  if (primaryLabel != null && onPrimary != null) ...[
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: primaryIcon != null
                          ? FilledButton.icon(
                              key: primaryKey,
                              onPressed: onPrimary,
                              style: collectionActionStyle(
                                minHeight: 48,
                                fontSize: 15.5,
                              ),
                              icon: Icon(primaryIcon, size: 19),
                              label: Text(primaryLabel!),
                            )
                          : FilledButton(
                              key: primaryKey,
                              onPressed: onPrimary,
                              style: collectionActionStyle(
                                minHeight: 48,
                                fontSize: 15.5,
                              ),
                              child: Text(primaryLabel!),
                            ),
                    ),
                  ],
                  if (secondaryLabel != null && onSecondary != null) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: secondaryKey,
                        onPressed: onSecondary,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 18,
                          ),
                          backgroundColor: isDark
                              ? Colors.white.withAlpha(14)
                              : tokens.ink.withAlpha(10),
                          foregroundColor: isDark ? Colors.white : tokens.ink,
                          side: BorderSide(
                            color: isDark
                                ? Colors.white.withAlpha(34)
                                : tokens.border,
                            width: 0.8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          textStyle: const TextStyle(
                            fontFamily: 'Urbanist',
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        icon: Icon(
                          secondaryIcon ?? Icons.wifi_tethering_rounded,
                          size: 18,
                        ),
                        label: Text(secondaryLabel!),
                      ),
                    ),
                  ],
                  if (footer != null) ...[
                    const SizedBox(height: 16),
                    footer!,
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

class CollectionEmpty extends StatelessWidget {
  const CollectionEmpty({
    super.key,
    required this.section,
    required this.query,
    this.onBrowse,
    this.onSecondaryAction,
  });
  final LibraryTab section;
  final String query;
  final VoidCallback? onBrowse;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      return CollectionEmptyCard(
        icon: CupertinoIcons.search,
        title: 'No matches found',
        message: 'Nothing matches “$trimmed”.',
      );
    }

    final (IconData icon, String title, String message) = switch (section) {
      LibraryTab.downloads => (
          CupertinoIcons.arrow_down_circle,
          'No downloads yet',
          'Save tracks for offline playback or bring music over from another device.',
        ),
      LibraryTab.liked => (
          CupertinoIcons.heart,
          'No liked songs yet',
          'Tap the heart on any song while listening to keep it here.',
        ),
      LibraryTab.radio => (
          CupertinoIcons.radiowaves_right,
          'No saved stations yet',
          'Save live stations in Radio to tune back in anytime.',
        ),
      LibraryTab.soundcloud => (
          Icons.cloud_outlined,
          'No saved SoundCloud tracks',
          'Search and save tracks or mixes from SoundCloud to build this list.',
        ),
      LibraryTab.ytmusic => (
          Icons.play_circle_outline_rounded,
          'No saved YouTube Music',
          'Search and save songs from YouTube Music to build this list.',
        ),
      LibraryTab.device => (
          Icons.folder_open_rounded,
          'No music folders linked',
          'Choose a local folder to browse MP3, FLAC, and M4A tracks.',
        ),
      LibraryTab.playlists => (
          CupertinoIcons.music_note_list,
          'No playlists yet',
          'Create a playlist to bring your favorite songs together.',
        ),
    };

    final (String actionLabel, IconData actionIcon) = switch (section) {
      LibraryTab.radio => ('Open Radio', CupertinoIcons.radiowaves_right),
      LibraryTab.device => ('Add Folder', Icons.create_new_folder_rounded),
      LibraryTab.playlists => ('New Playlist', Icons.add_rounded),
      LibraryTab.ytmusic => ('Search YouTube Music', Icons.search_rounded),
      LibraryTab.soundcloud => ('Search SoundCloud', Icons.search_rounded),
      _ => ('Browse Music', CupertinoIcons.music_note_2),
    };

    return CollectionEmptyCard(
      icon: icon,
      title: title,
      message: message,
      primaryLabel: onBrowse == null ? null : actionLabel,
      primaryIcon: onBrowse == null ? null : actionIcon,
      onPrimary: onBrowse,
      secondaryLabel: section == LibraryTab.downloads && onSecondaryAction != null
          ? 'Transfer via Wi-Fi'
          : null,
      secondaryIcon: Icons.wifi_tethering_rounded,
      onSecondary: onSecondaryAction,
    );
  }
}

LibraryGlyph playlistGlyph(String id) => switch (id) {
      'pl_liked' => LibraryGlyph.liked,
      'pl_device' => LibraryGlyph.device,
      'pl_downloads' => LibraryGlyph.downloads,
      'pl_soundcloud' => LibraryGlyph.soundcloud,
      'pl_recent' => LibraryGlyph.recent,
      _ => LibraryGlyph.playlists,
    };

class PlaylistsPlainHeader extends StatelessWidget {
  const PlaylistsPlainHeader({
    super.key,
    required this.playlistCount,
  });

  final int playlistCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topPad = MediaQuery.paddingOf(context).top;
    final countLabel =
        '$playlistCount ${playlistCount == 1 ? 'playlist' : 'playlists'}';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, topPad + 62, 20, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LibraryLanding(
                  child: Text(
                    'Playlists',
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      height: 1.08,
                      color: tokens.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$countLabel · Skift Library',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: tokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PlaylistCreatePromptCard extends StatelessWidget {
  const PlaylistCreatePromptCard({
    super.key,
    required this.onCreate,
  });

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardFill =
        isDark ? const Color(0xFF101115) : const Color(0xFFF3F1EC);
    final hairline = tokens.ink.withAlpha(isDark ? 20 : 18);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cardFill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: hairline, width: 0.7),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: tokens.ink.withAlpha(isDark ? 16 : 12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: tokens.ink.withAlpha(isDark ? 22 : 16),
                        width: 0.7,
                      ),
                    ),
                    child: Icon(
                      CupertinoIcons.music_note_list,
                      size: 21,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Create your first playlist',
                          style: TextStyle(
                            fontFamily: 'Urbanist',
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: tokens.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Collect favorite tracks, albums, and mixes in one place.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: tokens.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onCreate,
                style: collectionActionStyle(
                  minHeight: 44,
                  fontSize: 14.5,
                ),
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text('New Playlist'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CollectionPlaylistGroup extends StatelessWidget {
  const CollectionPlaylistGroup({
    super.key,
    required this.children,
  });

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardFill =
        isDark ? const Color(0xFF101115) : const Color(0xFFF3F1EC);
    final hairline = tokens.ink.withAlpha(isDark ? 18 : 16);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: hairline, width: 0.7),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                Divider(
                  height: 1,
                  thickness: 0.6,
                  indent: 76,
                  endIndent: 14,
                  color: tokens.ink.withAlpha(isDark ? 20 : 18),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class CollectionPlaylistRow extends StatelessWidget {
  const CollectionPlaylistRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.glyph,
    required this.onTap,
    this.onMore,
    this.pinned = false,
  });
  final String title;
  final String subtitle;
  final List<MediaTrack> tracks;
  final LibraryGlyph glyph;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final artwork = tracks
        .take(12)
        .where((t) => t.effectiveArtwork.isNotEmpty)
        .take(4)
        .toList();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              if (artwork.isEmpty)
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: tokens.ink.withAlpha(isDark ? 15 : 10),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: tokens.ink.withAlpha(isDark ? 22 : 16),
                      width: 0.7,
                    ),
                  ),
                  child: Center(child: LibraryIcon(glyph, size: 24)),
                )
              else
                PlaylistMosaicCover(
                  tracks: artwork,
                  size: 50,
                  radius: 11,
                  fallbackSvgAsset: 'assets/icons/lib_playlists.svg',
                  accent: tokens.accent,
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Urbanist',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.inkMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (pinned)
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: Icon(
                    Icons.push_pin_rounded,
                    size: 15,
                    color: tokens.inkMuted,
                  ),
                ),
              if (onMore != null)
                IconButton(
                  tooltip: 'Manage $title',
                  onPressed: onMore,
                  icon: Icon(
                    CupertinoIcons.ellipsis,
                    size: 19,
                    color: tokens.inkMuted,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: tokens.inkMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class PlaylistSyncOptions extends StatelessWidget {
  const PlaylistSyncOptions({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardFill =
        isDark ? const Color(0xFF101115) : const Color(0xFFF3F1EC);
    final hairline = tokens.ink.withAlpha(isDark ? 18 : 16);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cardFill,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: hairline, width: 0.7),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 2,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: tokens.ink,
            collapsedIconColor: tokens.inkMuted,
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF1DB954).withAlpha(isDark ? 32 : 24),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.sync_rounded,
                size: 20,
                color: Color(0xFF1DB954),
              ),
            ),
            title: Text(
              'Sync Spotify playlists',
              style: TextStyle(
                fontFamily: 'Urbanist',
                color: tokens.ink,
                fontSize: 14.8,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              'Import and keep your playlists updated',
              style: TextStyle(
                color: tokens.inkMuted,
                fontSize: 12,
              ),
            ),
            children: const [SpotifySyncBannerCard()],
          ),
        ),
      ),
    );
  }
}

class LibraryTransferButton extends StatelessWidget {
  const LibraryTransferButton({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => CollectionAction(
        label: 'BiShare (Audio Transfer)',
        icon: CupertinoIcons.antenna_radiowaves_left_right,
        onPressed: onTap,
      );
}
