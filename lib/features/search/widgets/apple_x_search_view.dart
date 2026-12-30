import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/artwork_url_resolver.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../shell/widgets/apple_x_dock.dart';
import '../song_catalog.dart';

typedef AppleXArtistAvatarData = ({String url, String localFilePath});

/// Resolves and caches a real artist profile photo for [AppleXArtistQuickStrip]
/// using cached channel/search results, disk-cached portraits, and live YTM
/// artist resolution.
final appleXArtistAvatarUrlProvider = FutureProvider.autoDispose
    .family<AppleXArtistAvatarData, String>((ref, artistName) async {
  final clean = artistName.trim();
  if (clean.isEmpty) return (url: '', localFilePath: '');

  final client = ref.watch(directYtMusicClientProvider);

  // 1. Synchronous memory cache hits (instant, zero flicker).
  final cachedArtist = client.peekCachedArtistByName(clean);
  final cachedArtistArt = cachedArtist?.artworkUrl.trim() ?? '';
  if (cachedArtistArt.isNotEmpty) {
    ref.keepAlive();
    return (url: cachedArtistArt, localFilePath: '');
  }
  final cachedChannel = client.peekCachedArtistChannel(artistName: clean);
  final cachedChannelArt = cachedChannel?.artworkUrl.trim() ?? '';
  if (cachedChannelArt.isNotEmpty) {
    ref.keepAlive();
    return (url: cachedChannelArt, localFilePath: '');
  }

  var disposed = false;
  ref.onDispose(() => disposed = true);

  final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));

  // 2. Live YTM artist profile resolution when online (deduplicated per name).
  if (!offline) {
    try {
      final resolved = await client.resolveArtistByName(clean);
      if (disposed) return (url: '', localFilePath: '');
      final resolvedArt = resolved?.artworkUrl.trim() ?? '';
      if (resolvedArt.isNotEmpty &&
          !ArtworkUrlResolver.isYoutubeVideoThumb(resolvedArt)) {
        ref.keepAlive();
        return (url: resolvedArt, localFilePath: '');
      }

      // Fallback: scan searchArtists for the first candidate carrying a portrait.
      final results = await client.searchArtists(clean, limit: 6);
      if (disposed) return (url: '', localFilePath: '');
      for (final candidate in results) {
        final url = candidate.artworkUrl.trim();
        if (url.isNotEmpty && !ArtworkUrlResolver.isYoutubeVideoThumb(url)) {
          ref.keepAlive();
          return (url: url, localFilePath: '');
        }
      }
      if (resolvedArt.isNotEmpty) {
        ref.keepAlive();
        return (url: resolvedArt, localFilePath: '');
      }
    } catch (_) {}
  }

  // 3. Disk-cached portrait fallback (offline or when live lookup fails).
  if (!kIsWeb && !disposed) {
    try {
      final key = 'listening-portrait:${clean.toLowerCase()}';
      final saved =
          await CachedNetworkImageProvider.defaultCacheManager.getFileFromCache(
        key,
      );
      if (!disposed && saved != null && await saved.file.exists()) {
        ref.keepAlive();
        return (url: '', localFilePath: saved.file.path);
      }
    } catch (_) {}
  }

  return (url: '', localFilePath: '');
});

/// The field stays mounted as the listener moves from browsing to editing to
/// results. The keyboard and caret belong to this section throughout.
class AppleXSearchSection extends StatelessWidget {
  const AppleXSearchSection({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.offlineMode,
    required this.source,
    required this.selectedKey,
    required this.active,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onBack,
    required this.onOpenMenu,
    required this.onSource,
    required this.child,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool offlineMode, active;
  final SongSource source;
  final Key selectedKey;
  static Color accentFor(bool dark) =>
      dark ? kAppleXAccent : const Color(0xFF7A5622);
  final ValueChanged<String> onChanged, onSubmitted;
  final VoidCallback onClear, onBack, onOpenMenu;
  final ValueChanged<SongSource> onSource;
  final Widget child;

  static const _sources = [
    SongSource.all,
    SongSource.youtube,
    SongSource.soundCloud,
    SongSource.device,
    SongSource.downloads,
    SongSource.lyrics,
  ];

  String get _hintText => switch (source) {
        SongSource.all => offlineMode
            ? 'Search files and downloads'
            : 'Artists, Songs, Lyrics and more',
        SongSource.lyrics => 'Search saved lyrics',
        _ => 'Search ${source.label}',
      };

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF101014);
    final muted = dark ? const Color(0xFF98989F) : const Color(0xFF67676C);
    final accent = accentFor(dark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!active) AppleXSearchTitleHeader(onOpenMenu: onOpenMenu),
        Padding(
          key: const Key('apple_x_floating_search_bar'),
          padding: const EdgeInsets.fromLTRB(16, 5, 16, 0),
          child: AppleXGlassCapsule(
            borderRadius: BorderRadius.circular(40),
            dark: dark,
            deeper: active,
            child: TextField(
              key: const Key('ytm_search_input'),
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.search,
              cursorColor: accent,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: ink,
              ),
              decoration: InputDecoration(
                hintText: _hintText,
                hintStyle: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  color: muted,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                prefixIcon: active
                    ? IconButton(
                        key: const Key('apple_x_search_back'),
                        tooltip: 'Back to browse',
                        onPressed: onBack,
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          color: ink,
                          size: 22,
                        ),
                      )
                    : Icon(CupertinoIcons.search, color: muted, size: 21),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (_, value, __) => value.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          key: const Key('ytm_search_clear_button'),
                          tooltip: 'Clear search',
                          onPressed: onClear,
                          icon:
                              Icon(Icons.close_rounded, size: 22, color: muted),
                        ),
                ),
                suffixIconConstraints: const BoxConstraints(maxWidth: 48),
              ),
              onChanged: onChanged,
              onSubmitted: onSubmitted,
            ),
          ),
        ),
        if (controller.text.trim().isNotEmpty)
          SingleChildScrollView(
            key: const Key('apple_x_search_sources'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                for (final option in _sources)
                  if (!offlineMode || !option.streaming)
                    Semantics(
                      key: source == option ? selectedKey : null,
                      selected: source == option,
                      button: true,
                      child: InkWell(
                        key: Key('search_source_${option.name}'),
                        onTap: () => onSource(option),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: source == option
                                      ? accent
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                            child: Text(
                              option == SongSource.all ? 'All' : option.label,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: source == option ? accent : muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        Expanded(child: child),
      ],
    );
  }
}

/// Shared row for instant matches and submitted searches.
class AppleXSearchMatch extends StatelessWidget {
  const AppleXSearchMatch({
    super.key,
    required this.title,
    required this.subtitle,
    required this.artwork,
    required this.onTap,
    this.localPath = '',
    this.artist = false,
    this.active = false,
    this.onMore,
    this.onSources,
  });

  final String title, subtitle, artwork, localPath;
  final bool artist, active;
  final VoidCallback onTap;
  final VoidCallback? onMore, onSources;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF101014);
    final muted = dark ? const Color(0xFF98989F) : const Color(0xFF67676C);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          border:
              Border(bottom: BorderSide(color: ink.withAlpha(49), width: .5)),
        ),
        child: Row(
          children: [
            TrackArtwork(
              imageUrl: artwork,
              localPath: localPath,
              seed: title.hashCode,
              size: 50,
              radius: artist ? 25 : 6,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: active ? appleXAccent(context) : ink,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                ],
              ),
            ),
            if (onSources != null)
              IconButton(
                tooltip: 'Choose version',
                onPressed: onSources,
                icon: Icon(Icons.layers_outlined, color: ink, size: 20),
              ),
            if (onMore != null)
              IconButton(
                tooltip: 'More actions',
                onPressed: onMore,
                icon: Icon(Icons.more_vert_rounded, color: ink, size: 21),
              ),
          ],
        ),
      ),
    );
  }
}

/// Search title and profile button above the search field.
class AppleXSearchTitleHeader extends StatelessWidget {
  const AppleXSearchTitleHeader({
    super.key,
    required this.onOpenMenu,
  });

  final VoidCallback onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF0E1217);

    return Padding(
      key: const Key('apple_x_search_title_header'),
      padding: const EdgeInsets.fromLTRB(18, 12, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              'Search',
              style: TextStyle(
                fontSize: 33,
                height: 1.05,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.9,
                color: ink,
              ),
            ),
          ),
          AppleXProfileAvatarButton(
            key: const Key('apple_x_search_menu_button'),
            onTap: onOpenMenu,
          ),
        ],
      ),
    );
  }
}

class _AppleXArtistAvatarSpec {
  const _AppleXArtistAvatarSpec({
    required this.name,
    this.artworkUrl = '',
    this.localCoverPath = '',
    required this.seed,
  });

  final String name;
  final String artworkUrl;
  final String localCoverPath;
  final int seed;
}

/// Horizontal circular artist quick-picks row inspired by Apple Music Search.
class AppleXArtistQuickStrip extends StatelessWidget {
  const AppleXArtistQuickStrip({
    super.key,
    required this.artists,
    required this.tracks,
    required this.onSelectArtist,
  });

  final List<String> artists;
  final List<MediaTrack> tracks;
  final ValueChanged<String> onSelectArtist;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white.withAlpha(224) : const Color(0xFF1D222A);

    final artByArtist = <String, MediaTrack>{};
    for (final t in tracks) {
      final key = t.artist.trim().toLowerCase();
      if (key.isEmpty || key == 'unknown artist') continue;
      if (!artByArtist.containsKey(key) && t.effectiveArtwork.isNotEmpty) {
        artByArtist[key] = t;
      }
    }

    final specs = <_AppleXArtistAvatarSpec>[];
    final seen = <String>{};
    for (final name in artists) {
      final clean = name.trim();
      final k = clean.toLowerCase();
      if (clean.isEmpty || !seen.add(k)) continue;
      final sample = artByArtist[k];
      specs.add(
        _AppleXArtistAvatarSpec(
          name: clean,
          artworkUrl: sample?.artworkUrl ?? '',
          localCoverPath: sample?.localCoverPath ?? '',
          seed: sample?.accentSeed ?? clean.hashCode.abs(),
        ),
      );
      if (specs.length >= 10) break;
    }

    if (specs.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      key: const Key('apple_x_artist_quick_strip'),
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: specs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, idx) {
          final spec = specs[idx];
          return _AppleXArtistCircleItem(
            spec: spec,
            dark: dark,
            ink: ink,
            onTap: () {
              HapticFeedback.selectionClick();
              onSelectArtist(spec.name);
            },
          );
        },
      ),
    );
  }
}

class _AppleXArtistCircleItem extends ConsumerWidget {
  const _AppleXArtistCircleItem({
    required this.spec,
    required this.dark,
    required this.ink,
    required this.onTap,
  });

  final _AppleXArtistAvatarSpec spec;
  final bool dark;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncAvatar = ref.watch(appleXArtistAvatarUrlProvider(spec.name));
    final avatar = asyncAvatar.valueOrNull;
    final resolvedUrl = avatar?.url ?? '';
    final resolvedFile = avatar?.localFilePath ?? '';
    final effectiveUrl = resolvedUrl.isNotEmpty ? resolvedUrl : spec.artworkUrl;
    final effectiveLocal =
        resolvedFile.isNotEmpty ? resolvedFile : spec.localCoverPath;

    Widget buildAvatarContent() {
      if (resolvedFile.isNotEmpty && !kIsWeb) {
        return Image.file(
          File(resolvedFile),
          key: ValueKey('artist_avatar_file_$resolvedFile'),
          width: 60,
          height: 60,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _ArtistMonogramCircle(
            name: spec.name,
            seed: spec.seed,
          ),
        );
      }
      if (effectiveUrl.isNotEmpty || effectiveLocal.isNotEmpty) {
        return TrackArtwork(
          key: ValueKey('artist_avatar_${effectiveUrl}_$effectiveLocal'),
          imageUrl: effectiveUrl,
          localPath: effectiveUrl.isNotEmpty ? '' : effectiveLocal,
          seed: spec.seed,
          size: 60,
          radius: 0,
        );
      }
      if (asyncAvatar.isLoading) {
        return const SkiftShimmer(
          child: SkeletonBox(
            width: 60,
            height: 60,
            radius: 999,
          ),
        );
      }
      return _ArtistMonogramCircle(
        name: spec.name,
        seed: spec.seed,
      );
    }

    return GestureDetector(
      key:
          Key('apple_x_artist_${spec.name.toLowerCase().replaceAll(' ', '_')}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 64,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withAlpha(dark ? 44 : 26),
                  width: 0.85,
                ),
              ),
              child: ClipOval(child: buildAvatarContent()),
            ),
            const SizedBox(height: 6),
            Text(
              spec.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtistMonogramCircle extends StatelessWidget {
  const _ArtistMonogramCircle({
    required this.name,
    required this.seed,
  });

  final String name;
  final int seed;

  static const _palettes = <(Color, Color)>[
    (Color(0xFF1F7AE0), Color(0xFF0E2C5E)),
    (Color(0xFFE03A6B), Color(0xFF5D1330)),
    (Color(0xFF10A866), Color(0xFF0B4631)),
    (Color(0xFFD67E1C), Color(0xFF5A2E07)),
    (Color(0xFF7B42E0), Color(0xFF2E1463)),
    (Color(0xFF168A9E), Color(0xFF0A3945)),
  ];

  @override
  Widget build(BuildContext context) {
    final (top, bottom) = _palettes[seed % _palettes.length];
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, bottom],
        ),
      ),
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _AppleXCategorySpec {
  const _AppleXCategorySpec({
    required this.title,
    required this.query,
    required this.primary,
    required this.secondary,
    required this.artworkAsset,
  });

  final String title;
  final String query;
  final Color primary;
  final Color secondary;
  final String artworkAsset;
}

const List<_AppleXCategorySpec> _kAppleXCategories = [
  _AppleXCategorySpec(
    title: 'DJ Mixes',
    query: 'DJ Mixes electronic',
    primary: Color(0xFF00C160),
    secondary: Color(0xFF004D28),
    artworkAsset: 'assets/illustrations/applex_categories/cat_dj_mixes.webp',
  ),
  _AppleXCategorySpec(
    title: 'Pop',
    query: 'Pop hits',
    primary: Color(0xFFF6558B),
    secondary: Color(0xFFB3255A),
    artworkAsset: 'assets/illustrations/applex_categories/cat_pop.jpg',
  ),
  _AppleXCategorySpec(
    title: 'OPM',
    query: 'Original Pilipino Music OPM',
    primary: Color(0xFF19A944),
    secondary: Color(0xFF0B5825),
    artworkAsset: 'assets/illustrations/applex_categories/cat_opm.webp',
  ),
  _AppleXCategorySpec(
    title: 'K-Pop',
    query: 'K-Pop top hits',
    primary: Color(0xFFF75A7F),
    secondary: Color(0xFFA9264E),
    artworkAsset: 'assets/illustrations/applex_categories/cat_kpop.webp',
  ),
  _AppleXCategorySpec(
    title: 'Alternative',
    query: 'Alternative rock indie',
    primary: Color(0xFFDFC400),
    secondary: Color(0xFF6B5800),
    artworkAsset: 'assets/illustrations/applex_categories/cat_alternative.webp',
  ),
  _AppleXCategorySpec(
    title: 'Hip-Hop/Rap',
    query: 'Hip-Hop Rap hits',
    primary: Color(0xFF5A87F5),
    secondary: Color(0xFF1E3C94),
    artworkAsset: 'assets/illustrations/applex_categories/cat_hiphop.webp',
  ),
  _AppleXCategorySpec(
    title: 'R&B',
    query: 'R&B Soul hits',
    primary: Color(0xFF8C66E8),
    secondary: Color(0xFF3E1C8A),
    artworkAsset: 'assets/illustrations/applex_categories/cat_rnb.webp',
  ),
  _AppleXCategorySpec(
    title: 'Rock',
    query: 'Rock anthems',
    primary: Color(0xFFF25E24),
    secondary: Color(0xFF8C2505),
    artworkAsset: 'assets/illustrations/applex_categories/cat_rock.webp',
  ),
  _AppleXCategorySpec(
    title: 'Film, TV & Stage',
    query: 'Film soundtrack score',
    primary: Color(0xFF9B5AE8),
    secondary: Color(0xFF3D1475),
    artworkAsset: 'assets/illustrations/applex_categories/cat_film_tv.webp',
  ),
  _AppleXCategorySpec(
    title: 'Hits',
    query: 'Top global hits',
    primary: Color(0xFFE5BA0E),
    secondary: Color(0xFF8C6900),
    artworkAsset: 'assets/illustrations/applex_categories/cat_hits.webp',
  ),
  _AppleXCategorySpec(
    title: 'Party',
    query: 'Party dance hits',
    primary: Color(0xFFC92890),
    secondary: Color(0xFF6F1154),
    artworkAsset: 'assets/illustrations/applex_categories/cat_party.webp',
  ),
  _AppleXCategorySpec(
    title: 'Motivation',
    query: 'Workout motivation music',
    primary: Color(0xFFC20E42),
    secondary: Color(0xFF5D041E),
    artworkAsset: 'assets/illustrations/applex_categories/cat_motivation.webp',
  ),
  _AppleXCategorySpec(
    title: 'Feel Good',
    query: 'Feel good upbeat songs',
    primary: Color(0xFFE08819),
    secondary: Color(0xFF7B4105),
    artworkAsset: 'assets/illustrations/applex_categories/cat_feel_good.webp',
  ),
  _AppleXCategorySpec(
    title: 'Focus',
    query: 'Deep focus instrumental',
    primary: Color(0xFFA86A08),
    secondary: Color(0xFF4F2E02),
    artworkAsset: 'assets/illustrations/applex_categories/cat_focus.webp',
  ),
  _AppleXCategorySpec(
    title: 'Decades',
    query: '80s 90s 2000s classic hits',
    primary: Color(0xFF9C7C24),
    secondary: Color(0xFF473306),
    artworkAsset: 'assets/illustrations/applex_categories/cat_decades.webp',
  ),
  _AppleXCategorySpec(
    title: 'Chill',
    query: 'Chill acoustic late night',
    primary: Color(0xFF147684),
    secondary: Color(0xFF08323B),
    artworkAsset: 'assets/illustrations/applex_categories/cat_chill.webp',
  ),
  _AppleXCategorySpec(
    title: 'Feeling Blue',
    query: 'Sad chill indie ballad',
    primary: Color(0xFF2860A8),
    secondary: Color(0xFF0F294D),
    artworkAsset:
        'assets/illustrations/applex_categories/cat_feeling_blue.webp',
  ),
  _AppleXCategorySpec(
    title: 'Sleep',
    query: 'Sleep ambient calm',
    primary: Color(0xFF752CC4),
    secondary: Color(0xFF2F0F5C),
    artworkAsset: 'assets/illustrations/applex_categories/cat_sleep.webp',
  ),
  _AppleXCategorySpec(
    title: 'Classical',
    query: 'Classical symphony piano violin',
    primary: Color(0xFFE83658),
    secondary: Color(0xFF750B20),
    artworkAsset: 'assets/illustrations/applex_categories/cat_classical.webp',
  ),
  _AppleXCategorySpec(
    title: 'Spatial Audio',
    query: 'Spatial audio lossless hits',
    primary: Color(0xFF2E74F7),
    secondary: Color(0xFF13388F),
    artworkAsset: 'assets/illustrations/applex_categories/cat_spatial.webp',
  ),
  _AppleXCategorySpec(
    title: 'Jazz',
    query: 'Smooth jazz saxophone',
    primary: Color(0xFF244294),
    secondary: Color(0xFF0A163D),
    artworkAsset: 'assets/illustrations/applex_categories/cat_jazz.webp',
  ),
  _AppleXCategorySpec(
    title: 'Indie',
    query: 'Indie dream pop bedroom',
    primary: Color(0xFFE86A3C),
    secondary: Color(0xFF7D2A14),
    artworkAsset: 'assets/illustrations/applex_categories/cat_indie.webp',
  ),
  _AppleXCategorySpec(
    title: 'Acoustic',
    query: 'Acoustic unplugged guitar',
    primary: Color(0xFFD48433),
    secondary: Color(0xFF6B370E),
    artworkAsset: 'assets/illustrations/applex_categories/cat_acoustic.webp',
  ),
  _AppleXCategorySpec(
    title: 'Electronic',
    query: 'Electronic synthwave house',
    primary: Color(0xFF00A8C6),
    secondary: Color(0xFF07495E),
    artworkAsset: 'assets/illustrations/applex_categories/cat_electronic.webp',
  ),
  _AppleXCategorySpec(
    title: 'Lo-Fi',
    query: 'Lo-Fi beats study',
    primary: Color(0xFF664EE0),
    secondary: Color(0xFF281C6E),
    artworkAsset: 'assets/illustrations/applex_categories/cat_lofi.webp',
  ),
  _AppleXCategorySpec(
    title: 'City Pop',
    query: 'Japanese City Pop retro',
    primary: Color(0xFFF04A82),
    secondary: Color(0xFF8A1845),
    artworkAsset: 'assets/illustrations/applex_categories/cat_city_pop.webp',
  ),
  _AppleXCategorySpec(
    title: 'J-Pop',
    query: 'J-Pop top hits',
    primary: Color(0xFFF03E72),
    secondary: Color(0xFF7A1238),
    artworkAsset: 'assets/illustrations/applex_categories/cat_jpop.webp',
  ),
  _AppleXCategorySpec(
    title: 'Pop Latino',
    query: 'Pop Latino reggaeton hits',
    primary: Color(0xFFF54C6B),
    secondary: Color(0xFF7D142A),
    artworkAsset: 'assets/illustrations/applex_categories/cat_latin.webp',
  ),
];

// Only the bundled images above the fold. No artist or network lookups.
Iterable<ImageProvider> get appleXSearchCovers =>
    _kAppleXCategories.take(6).map((item) => AssetImage(item.artworkAsset));

/// Builds the 2-column AppleX Browse Categories slivers matching the 2026
/// Apple Music Search editorial grid.
List<Widget> buildAppleXBrowseCategorySlivers({
  required BuildContext context,
  required ValueChanged<String> onSelectQuery,
}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final headingColor = dark ? Colors.white : const Color(0xFF0E1217);

  return [
    SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Text(
          'Browse Categories',
          key: const Key('apple_x_browse_categories_heading'),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.35,
            color: headingColor,
          ),
        ),
      ),
    ),
    SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        key: const Key('apple_x_browse_categories_grid'),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.56,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final spec = _kAppleXCategories[index];
            return _AppleXCategoryCard(
              spec: spec,
              onTap: () {
                HapticFeedback.selectionClick();
                onSelectQuery(spec.query);
              },
            );
          },
          childCount: _kAppleXCategories.length,
        ),
      ),
    ),
  ];
}

class _AppleXCategoryCard extends StatefulWidget {
  const _AppleXCategoryCard({
    required this.spec,
    required this.onTap,
  });

  final _AppleXCategorySpec spec;
  final VoidCallback onTap;

  @override
  State<_AppleXCategoryCard> createState() => _AppleXCategoryCardState();
}

class _AppleXCategoryCardState extends State<_AppleXCategoryCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final radius = BorderRadius.circular(14);

    return GestureDetector(
      key: Key('apple_x_cat_${spec.title.toLowerCase().replaceAll(' ', '_')}'),
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.965 : 1.0,
        duration: Duration(milliseconds: _pressed ? 80 : 150),
        curve: Curves.easeOutCubic,
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [spec.primary, spec.secondary],
                  ),
                ),
              ),
              Image.asset(
                spec.artworkAsset,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
              // Soft bottom scrim for crisp bottom-left editorial title
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.35, 1.0],
                    colors: [Colors.transparent, Color(0x88000000)],
                  ),
                ),
              ),
              // Subtle glass rim around card edge
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: Colors.white.withAlpha(28),
                    width: 0.65,
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 10,
                bottom: 10,
                child: Text(
                  spec.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                    color: Colors.white,
                    shadows: [
                      Shadow(
                        color: Color(0x66000000),
                        blurRadius: 6,
                        offset: Offset(0, 1),
                      ),
                    ],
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
