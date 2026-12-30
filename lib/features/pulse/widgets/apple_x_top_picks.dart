import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/home_feed.dart';
import '../../../core/models/media_track.dart';
import '../../../core/models/music_style.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/track_artwork.dart';

double _pickSmootherStep(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * x * (x * (x * 6.0 - 15.0) + 10.0);
}

Color _sleevePigment(CoverAtmosphere atmosphere) {
  final mid = Color.lerp(atmosphere.darkMid, atmosphere.darkBottom, 0.52)!;
  final lifted = Color.lerp(mid, atmosphere.glowColor, 0.14)!;
  return Color.lerp(lifted, const Color(0xFF101012), 0.28)!;
}

String _distinctArtistsLine(List<MediaTrack> tracks, {int max = 3}) {
  final seen = <String>{};
  final names = <String>[];
  for (final t in tracks) {
    final clean = t.artist.trim();
    final key = clean.toLowerCase();
    if (clean.isEmpty || key == 'unknown artist') continue;
    if (seen.add(key)) {
      names.add(clean);
      if (names.length >= max) break;
    }
  }
  if (names.isEmpty) return '';
  return names.join(', ');
}

/// Editorial "Top Picks for You" carousel for AppleX Home.
///
/// Built around real cover-extracted matte vinyl sleeves, an analog
/// contact-sheet Heavy Rotation card, and horizontal depth parallax — zero
/// stock gradients or generic marketing copy.
class AppleXTopPicksCarousel extends StatefulWidget {
  const AppleXTopPicksCarousel({
    super.key,
    required this.loadedTracks,
    required this.recentTracks,
    required this.featuredItems,
    required this.likedCount,
    required this.onShuffleDiscovery,
    required this.onOpenLiked,
    required this.onPlayTrack,
    required this.onOpenCollection,
  });

  final List<MediaTrack> loadedTracks;
  final List<MediaTrack> recentTracks;
  final List<YtmHomeCardItem> featuredItems;
  final int likedCount;
  final VoidCallback onShuffleDiscovery;
  final VoidCallback onOpenLiked;
  final void Function(MediaTrack track) onPlayTrack;
  final void Function(YtmHomeCardItem item) onOpenCollection;

  @override
  State<AppleXTopPicksCarousel> createState() => _AppleXTopPicksCarouselState();
}

class _AppleXTopPicksCarouselState extends State<AppleXTopPicksCarousel> {
  static const double _cardWidth = 262.0;
  static const double _cardGap = 14.0;
  static const double _cardStride = _cardWidth + _cardGap;
  static const double _carouselHeight = 338.0;

  late final ScrollController _railCtrl;

  @override
  void initState() {
    super.initState();
    _railCtrl = ScrollController();
  }

  @override
  void dispose() {
    _railCtrl.dispose();
    super.dispose();
  }

  double _parallaxForIndex(int index) {
    if (!_railCtrl.hasClients) return 0.0;
    final offset = _railCtrl.offset;
    final delta = (index * _cardStride - offset) / _cardStride;
    return delta.clamp(-1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final discoveryLead = widget.loadedTracks
            .where((t) => t.effectiveArtwork.trim().isNotEmpty)
            .firstOrNull ??
        widget.recentTracks
            .where((t) => t.effectiveArtwork.trim().isNotEmpty)
            .firstOrNull;
    final discoveryTracks = widget.loadedTracks.isNotEmpty
        ? widget.loadedTracks
        : widget.recentTracks;

    final contactTracks = <MediaTrack>[];
    final seenArt = <String>{};
    for (final t in [...widget.recentTracks, ...widget.loadedTracks]) {
      final art = t.effectiveArtwork.trim();
      final key = art.isNotEmpty ? art : t.id;
      if (seenArt.add(key)) {
        contactTracks.add(t);
        if (contactTracks.length >= 3) break;
      }
    }

    final totalCards = 2 + widget.featuredItems.length;

    return SizedBox(
      height: _carouselHeight,
      child: ListView.separated(
        key: const Key('apple_x_top_picks_carousel'),
        controller: _railCtrl,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        physics: const BouncingScrollPhysics(),
        itemCount: totalCards,
        separatorBuilder: (_, __) => const SizedBox(width: _cardGap),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _ParallaxCardSlot(
              controller: _railCtrl,
              index: index,
              parallaxOf: _parallaxForIndex,
              childBuilder: (parallax) => _DiscoveryEditorialCard(
                key: const Key('apple_x_discovery_station_card'),
                leadTrack: discoveryLead,
                tracks: discoveryTracks,
                parallax: parallax,
                onTap: () {
                  HapticFeedback.mediumImpact();
                  widget.onShuffleDiscovery();
                },
              ),
            );
          }
          if (index == 1) {
            return _ParallaxCardSlot(
              controller: _railCtrl,
              index: index,
              parallaxOf: _parallaxForIndex,
              childBuilder: (_) => _FavoritesContactSheetCard(
                key: const Key('apple_x_favorites_mix_card'),
                tracks: contactTracks,
                likedCount: widget.likedCount,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onOpenLiked();
                },
                onQuickPlay: contactTracks.isEmpty
                    ? widget.onOpenLiked
                    : () {
                        HapticFeedback.mediumImpact();
                        widget.onPlayTrack(contactTracks.first);
                      },
              ),
            );
          }

          final item = widget.featuredItems[index - 2];
          return _ParallaxCardSlot(
            controller: _railCtrl,
            index: index,
            parallaxOf: _parallaxForIndex,
            childBuilder: (parallax) => _FeaturedSleeveCard(
              key: Key('apple_x_featured_pick_${item.id}'),
              item: item,
              parallax: parallax,
              onTap: () {
                HapticFeedback.selectionClick();
                if (item.track != null) {
                  widget.onPlayTrack(item.track!);
                } else {
                  widget.onOpenCollection(item);
                }
              },
            ),
          );
        },
      ),
    );
  }
}

class _ParallaxCardSlot extends StatefulWidget {
  const _ParallaxCardSlot({
    required this.controller,
    required this.index,
    required this.parallaxOf,
    required this.childBuilder,
  });

  final ScrollController controller;
  final int index;
  final double Function(int) parallaxOf;
  final Widget Function(double parallax) childBuilder;

  @override
  State<_ParallaxCardSlot> createState() => _ParallaxCardSlotState();
}

class _ParallaxCardSlotState extends State<_ParallaxCardSlot> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        if (!_pressed) setState(() => _pressed = true);
      },
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.974 : 1.0,
        duration: Duration(milliseconds: _pressed ? 85 : 165),
        curve: Curves.easeOutCubic,
        child: AnimatedBuilder(
          animation: widget.controller,
          builder: (_, __) => widget.childBuilder(
            widget.parallaxOf(widget.index),
          ),
        ),
      ),
    );
  }
}

/// Archetype 1: Swiss editorial vinyl sleeve driven by real discovery artwork
/// and its extracted dominant pigment color.
class _DiscoveryEditorialCard extends StatefulWidget {
  const _DiscoveryEditorialCard({
    super.key,
    required this.leadTrack,
    required this.tracks,
    required this.parallax,
    required this.onTap,
  });

  final MediaTrack? leadTrack;
  final List<MediaTrack> tracks;
  final double parallax;
  final VoidCallback onTap;

  @override
  State<_DiscoveryEditorialCard> createState() =>
      _DiscoveryEditorialCardState();
}

class _DiscoveryEditorialCardState extends State<_DiscoveryEditorialCard> {
  Future<CoverAtmosphere>? _atmosphereFuture;

  void _resolve() {
    final t = widget.leadTrack;
    _atmosphereFuture = t == null ? null : CoverColorExtractor.resolve(t);
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _DiscoveryEditorialCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.leadTrack?.effectiveArtwork !=
        widget.leadTrack?.effectiveArtwork) {
      _resolve();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lead = widget.leadTrack;
    final artists = _distinctArtistsLine(widget.tracks, max: 3);
    final trackCount = widget.tracks.length;

    Widget buildCard(CoverAtmosphere? atm) {
      final pigment =
          atm == null ? const Color(0xFF161618) : _sleevePigment(atm);
      const meltSteps = 16;

      return GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: _AppleXTopPicksCarouselState._cardWidth,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: pigment,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withAlpha(34),
              width: 0.85,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (lead != null)
                Positioned(
                  top: 0,
                  left: -18,
                  right: -18,
                  height: 232,
                  child: Transform.translate(
                    offset: Offset(widget.parallax * 14.0, 0),
                    child: TrackArtwork(
                      imageUrl: lead.artworkUrl,
                      localPath: lead.localCoverPath,
                      seed: lead.accentSeed,
                      size: 300,
                      radius: 0,
                      disableOuterClip: true,
                    ),
                  ),
                )
              else
                const ColoredBox(color: Color(0xFF18181B)),
              // C2 smooth cover-to-pigment dissolve (zero hard seam)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withAlpha(36),
                          Colors.transparent,
                          for (var i = 1; i <= meltSteps; i++)
                            pigment.withAlpha(
                              (_pickSmootherStep(i / meltSteps) * 255).round(),
                            ),
                          pigment,
                        ],
                        stops: [
                          0.0,
                          0.28,
                          for (var i = 1; i <= meltSteps; i++)
                            0.36 + (i / meltSteps) * 0.34,
                          1.0,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Subtle editorial catalog plate top-left
              Positioned(
                top: 13,
                left: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: Colors.black.withAlpha(118),
                    border: Border.all(
                      color: Colors.white.withAlpha(34),
                      width: 0.55,
                    ),
                  ),
                  child: Text(
                    'MIX 01',
                    style: SkiftTheme.mono(
                      size: 9.5,
                      weight: FontWeight.w700,
                      color: Colors.white.withAlpha(232),
                    ),
                  ),
                ),
              ),
              // Editorial sleeve typography & tactile white Play button
              Positioned(
                left: 16,
                right: 14,
                bottom: 15,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'FOR YOU',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                        color: Colors.white.withAlpha(178),
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Discovery Station',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 22,
                        height: 1.08,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      artists.isNotEmpty ? artists : 'Shuffle your library',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withAlpha(188),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 24,
                          height: 0.8,
                          color: Colors.white.withAlpha(76),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            trackCount > 0
                                ? '$trackCount ${trackCount == 1 ? 'TRACK' : 'TRACKS'}'
                                : 'READY TO PLAY',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SkiftTheme.mono(
                              size: 10,
                              weight: FontWeight.w600,
                              color: Colors.white.withAlpha(172),
                            ),
                          ),
                        ),
                        Container(
                          width: 38,
                          height: 38,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.play_arrow_rounded,
                              size: 22,
                              color: Color(0xFF0B0B0D),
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

    if (lead == null) return buildCard(null);
    return FutureBuilder<CoverAtmosphere>(
      key: ValueKey(lead.effectiveArtwork),
      future: _atmosphereFuture,
      initialData: CoverColorExtractor.peekCached(lead),
      builder: (_, snap) => buildCard(snap.data),
    );
  }
}

/// Archetype 2: Analog darkroom contact-sheet card for Heavy Rotation / Favorites.
class _FavoritesContactSheetCard extends StatelessWidget {
  const _FavoritesContactSheetCard({
    super.key,
    required this.tracks,
    required this.likedCount,
    required this.onTap,
    required this.onQuickPlay,
  });

  final List<MediaTrack> tracks;
  final int likedCount;
  final VoidCallback onTap;
  final VoidCallback onQuickPlay;

  @override
  Widget build(BuildContext context) {
    final lead = tracks.firstOrNull;
    final countLabel = likedCount.toString().padLeft(2, '0');

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: _AppleXTopPicksCarouselState._cardWidth,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: const Color(0xFF121214),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.white.withAlpha(34),
            width: 0.85,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Editorial Swiss index header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FAVORITES',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                          color: Colors.white.withAlpha(142),
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Heavy Rotation',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 21,
                          height: 1.08,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.55,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  countLabel,
                  style: TextStyle(
                    fontSize: 28,
                    height: 0.95,
                    fontWeight: FontWeight.w300,
                    letterSpacing: -1.0,
                    color: Colors.white.withAlpha(62),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Contact-sheet 3-frame real artwork proof strip
            Expanded(
              child: tracks.isEmpty
                  ? Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: const Color(0xFF1B1B1F),
                        border: Border.all(
                          color: Colors.white.withAlpha(18),
                          width: 0.6,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.library_music_outlined,
                        size: 30,
                        color: Colors.white.withAlpha(90),
                      ),
                    )
                  : Row(
                      children: [
                        for (var i = 0; i < tracks.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            flex: i == 0 ? 14 : 10,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: Colors.white.withAlpha(24),
                                    width: 0.6,
                                  ),
                                ),
                                child: SizedBox.expand(
                                  child: TrackArtwork(
                                    imageUrl: tracks[i].artworkUrl,
                                    localPath: tracks[i].localCoverPath,
                                    seed: tracks[i].accentSeed,
                                    size: 160,
                                    radius: 9,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
            const SizedBox(height: 14),
            Divider(
              height: 1,
              thickness: 0.6,
              color: Colors.white.withAlpha(24),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lead != null
                            ? context.musicTitle(lead.title)
                            : 'Liked Songs',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 1.5),
                      Text(
                        lead != null
                            ? context.musicArtist(lead.artist)
                            : 'Open your saved tracks',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withAlpha(148),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onQuickPlay,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 22,
                        color: Color(0xFF0B0B0D),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Archetype 3: Cover-matched full-bleed editorial sleeve card for real feed
/// albums, playlists, and standout singles with horizontal depth parallax.
class _FeaturedSleeveCard extends StatefulWidget {
  const _FeaturedSleeveCard({
    super.key,
    required this.item,
    required this.parallax,
    required this.onTap,
  });

  final YtmHomeCardItem item;
  final double parallax;
  final VoidCallback onTap;

  @override
  State<_FeaturedSleeveCard> createState() => _FeaturedSleeveCardState();
}

class _FeaturedSleeveCardState extends State<_FeaturedSleeveCard> {
  Future<CoverAtmosphere>? _atmosphereFuture;

  MediaTrack get _probeTrack =>
      widget.item.track ??
      MediaTrack(
        id: widget.item.id,
        title: widget.item.title,
        artist: widget.item.subtitle,
        provider: TrackProvider.ytmusic,
        artworkUrl: widget.item.artworkUrl,
        localCoverPath: widget.item.localCoverPath,
        accentSeed: widget.item.id.hashCode.abs(),
      );

  void _resolve() {
    final t = _probeTrack;
    _atmosphereFuture = t.effectiveArtwork.trim().isEmpty
        ? null
        : CoverColorExtractor.resolve(t);
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _FeaturedSleeveCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.artworkUrl != widget.item.artworkUrl ||
        oldWidget.item.localCoverPath != widget.item.localCoverPath) {
      _resolve();
    }
  }

  String get _kindLabel => switch (widget.item.kind) {
        YtmHomeItemKind.album => 'ALBUM',
        YtmHomeItemKind.playlist => 'PLAYLIST',
        YtmHomeItemKind.artist => 'ARTIST',
        YtmHomeItemKind.video => 'VIDEO',
        YtmHomeItemKind.song => 'SINGLE',
      };

  @override
  Widget build(BuildContext context) {
    final probe = _probeTrack;
    const meltSteps = 16;

    Widget buildCard(CoverAtmosphere? atm) {
      final pigment =
          atm == null ? const Color(0xFF151517) : _sleevePigment(atm);

      return GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: _AppleXTopPicksCarouselState._cardWidth,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: pigment,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withAlpha(34),
              width: 0.85,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: 0,
                left: -18,
                right: -18,
                height: 244,
                child: Transform.translate(
                  offset: Offset(widget.parallax * 14.0, 0),
                  child: TrackArtwork(
                    imageUrl: widget.item.artworkUrl,
                    localPath: widget.item.localCoverPath,
                    seed: widget.item.id.hashCode.abs(),
                    size: 310,
                    radius: 0,
                    disableOuterClip: true,
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.transparent,
                          for (var i = 1; i <= meltSteps; i++)
                            pigment.withAlpha(
                              (_pickSmootherStep(i / meltSteps) * 255).round(),
                            ),
                          pigment,
                        ],
                        stops: [
                          0.0,
                          0.42,
                          for (var i = 1; i <= meltSteps; i++)
                            0.44 + (i / meltSteps) * 0.30,
                          1.0,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 14,
                bottom: 15,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _kindLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.35,
                              color: Colors.white.withAlpha(178),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 19,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.45,
                              color: Colors.white,
                            ),
                          ),
                          if (widget.item.subtitle.trim().isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              widget.item.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withAlpha(188),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withAlpha(32),
                        border: Border.all(
                          color: Colors.white.withAlpha(64),
                          width: 0.7,
                        ),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: 21,
                          color: Colors.white,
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

    if (probe.effectiveArtwork.trim().isEmpty) return buildCard(null);
    return FutureBuilder<CoverAtmosphere>(
      key: ValueKey(probe.effectiveArtwork),
      future: _atmosphereFuture,
      initialData: CoverColorExtractor.peekCached(probe),
      builder: (_, snap) => buildCard(snap.data),
    );
  }
}
