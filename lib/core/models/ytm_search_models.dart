import 'media_track.dart';

/// YouTube Music search category chips (`Songs` is always the default).
enum YtmSearchCategory {
  songs('songs', 'Songs'),
  artists('artists', 'Artists'),
  albums('albums', 'Albums'),
  videos('videos', 'Videos'),
  playlists('playlists', 'Playlists');

  const YtmSearchCategory(this.filterParam, this.label);

  final String filterParam;
  final String label;
}

/// YouTube Music artist item returned by search or instant suggestions.
class YtmArtistResult {
  const YtmArtistResult({
    required this.browseId,
    required this.name,
    this.subtitle = 'Artist',
    this.artworkUrl = '',
    this.shufflePlaylistId = '',
  });

  final String browseId;
  final String name;
  final String subtitle;
  final String artworkUrl;
  final String shufflePlaylistId;
}

/// YouTube Music album / single / EP item returned by search or suggestions.
class YtmAlbumResult {
  const YtmAlbumResult({
    required this.browseId,
    required this.title,
    this.artist = '',
    this.year = '',
    this.typeLabel = 'Album',
    this.artworkUrl = '',
    this.playlistId = '',
  });

  final String browseId;
  final String title;
  final String artist;
  final String year;
  final String typeLabel;
  final String artworkUrl;
  final String playlistId;

  String get formattedSubtitle {
    final parts = <String>[
      if (typeLabel.isNotEmpty) typeLabel,
      if (artist.isNotEmpty) artist,
      if (year.isNotEmpty) year,
    ];
    return parts.isEmpty ? 'Album' : parts.join(' · ');
  }
}

/// YouTube Music playlist item returned by search.
class YtmPlaylistResult {
  const YtmPlaylistResult({
    required this.browseId,
    required this.title,
    this.author = '',
    this.trackCountText = '',
    this.artworkUrl = '',
  });

  final String browseId;
  final String title;
  final String author;
  final String trackCountText;
  final String artworkUrl;

  String get formattedSubtitle {
    final parts = <String>[
      if (author.isNotEmpty) author,
      if (trackCountText.isNotEmpty) trackCountText,
    ];
    return parts.isEmpty ? 'Playlist' : parts.join(' · ');
  }
}

/// One page of paginated YouTube Music search results along with an InnerTube
/// continuation token (if more results can be loaded on scroll) and optional
/// spelling correction (`Showing results for ...` / `Did you mean ...`).
class YtmSearchPage<T> {
  const YtmSearchPage({
    required this.items,
    this.continuationToken,
    this.correctedQuery,
  });

  final List<T> items;
  final String? continuationToken;
  final String? correctedQuery;

  bool get hasMore =>
      continuationToken != null && continuationToken!.trim().isNotEmpty;
}

/// Live instant suggestions returned while typing in the standalone Search bar:
/// popular keyword queries plus the closest matching songs, artists, and albums.
class YtmInstantSuggestions {
  const YtmInstantSuggestions({
    required this.query,
    this.keywords = const [],
    this.topSongs = const [],
    this.topArtists = const [],
    this.topAlbums = const [],
    this.topPlaylists = const [],
  });

  const YtmInstantSuggestions.empty([this.query = ''])
      : keywords = const [],
        topSongs = const [],
        topArtists = const [],
        topAlbums = const [],
        topPlaylists = const [];

  final String query;
  final List<String> keywords;
  final List<MediaTrack> topSongs;
  final List<YtmArtistResult> topArtists;
  final List<YtmAlbumResult> topAlbums;
  final List<YtmPlaylistResult> topPlaylists;

  bool get isEmpty =>
      keywords.isEmpty &&
      topSongs.isEmpty &&
      topArtists.isEmpty &&
      topAlbums.isEmpty &&
      topPlaylists.isEmpty;
}

/// Content type of a horizontal carousel shelf on a YouTube Music Artist page.
enum YtmArtistShelfKind {
  albums,
  singles,
  videos,
  playlists,
  artists,
}

/// One horizontal carousel section on a YouTube Music Artist Channel
/// (`Albums`, `Singles & EPs`, `Videos`, `Featured on`, `Fans might also like`).
class YtmArtistShelf {
  const YtmArtistShelf({
    required this.title,
    required this.kind,
    this.moreBrowseId = '',
    this.moreParams = '',
    this.albums = const [],
    this.playlists = const [],
    this.videos = const [],
    this.artists = const [],
  });

  final String title;
  final YtmArtistShelfKind kind;
  final String moreBrowseId;
  final String moreParams;
  final List<YtmAlbumResult> albums;
  final List<YtmPlaylistResult> playlists;
  final List<MediaTrack> videos;
  final List<YtmArtistResult> artists;

  bool get hasMore => moreBrowseId.trim().isNotEmpty;

  bool get isEmpty =>
      albums.isEmpty &&
      playlists.isEmpty &&
      videos.isEmpty &&
      artists.isEmpty;
}

/// Full YouTube Music Artist Channel payload mirroring the official YT Music
/// artist page: hero header, Top Songs preview + `Show all` endpoint, and
/// structured discography/related shelves.
class YtmArtistChannelData {
  const YtmArtistChannelData({
    required this.browseId,
    required this.name,
    this.artworkUrl = '',
    this.subscribersText = '',
    this.description = '',
    this.topSongs = const [],
    this.songsBrowseId = '',
    this.songsParams = '',
    this.shufflePlaylistId = '',
    this.radioPlaylistId = '',
    this.shelves = const [],
  });

  final String browseId;
  final String name;
  final String artworkUrl;
  final String subscribersText;
  final String description;
  final List<MediaTrack> topSongs;
  final String songsBrowseId;
  final String songsParams;
  final String shufflePlaylistId;
  final String radioPlaylistId;
  final List<YtmArtistShelf> shelves;

  bool get hasMoreSongs => songsBrowseId.trim().isNotEmpty;
}

/// Official YouTube Music Up Next radio tuner chip (e.g. `All`, `Popular`,
/// `Discover`, `Deep cuts`, `Workout`, `Party`, genre/decade filters).
class YtmRadioTunerChip {
  const YtmRadioTunerChip({
    required this.label,
    this.playlistId = '',
    this.params = '',
    this.isSelected = false,
  });

  final String label;
  final String playlistId;
  final String params;
  final bool isSelected;

  bool get canTune => playlistId.trim().isNotEmpty || params.trim().isNotEmpty;
}

/// One stateful page from YouTube Music's `next` Up Next / Radio neural engine
/// (`RDAMVM<videoId>`, `nextRadioContinuationData`, `automixPreviewVideoRenderer`,
/// `subHeaderChipCloud` tuner chips, and `MPTRt_` Related tab browse ID).
class YtmRadioPage {
  const YtmRadioPage({
    this.tracks = const [],
    this.continuationToken = '',
    this.playlistId = '',
    this.relatedBrowseId = '',
    this.tunerChips = const [],
    this.automixPlaylistId = '',
    this.automixParams = '',
    this.visitorData = '',
  });

  final List<MediaTrack> tracks;
  final String continuationToken;
  final String playlistId;
  final String relatedBrowseId;
  final List<YtmRadioTunerChip> tunerChips;
  final String automixPlaylistId;
  final String automixParams;
  final String visitorData;

  bool get hasContinuation => continuationToken.trim().isNotEmpty;
  bool get hasAutomix => automixPlaylistId.trim().isNotEmpty;
}

/// Splits a multi-artist credit string (e.g. `"Adie, Janine Berdin"` or
/// `"Arthur Nery feat. Adie"`) into individual selectable artist names while
/// preserving known comma-containing monikers like `"Tyler, The Creator"`.
List<String> splitArtistCredits(String rawArtist) {
  final trimmed = rawArtist.trim();
  if (trimmed.isEmpty) return const [];

  const placeholderNames = <String>{
    'unknown artist',
    'youtube music',
    'skift crate',
    'independent artist',
    'live radio',
    'various artists',
  };
  if (placeholderNames.contains(trimmed.toLowerCase())) {
    return const [];
  }

  // Protect ", The " (e.g. "Tyler, The Creator") before splitting on commas.
  const commaTheSentinel = '\u0000THE\u0000';
  final protected = trimmed.replaceAllMapped(
    RegExp(r',\s+the\b', caseSensitive: false),
    (m) => '$commaTheSentinel${m.group(0)!.substring(1)}',
  );

  final parts = protected
      .split(
        RegExp(
          r'\s*(?:,|;|\bfeat\.?|\bft\.?|\bfeaturing\b|\bwith\b|×|\s+x\s+|\s+&\s+)\s*',
          caseSensitive: false,
        ),
      )
      .map((p) => p.replaceAll(commaTheSentinel, ',').trim())
      .where((p) => p.isNotEmpty && !placeholderNames.contains(p.toLowerCase()))
      .toList();

  final deduped = <String>[];
  final seen = <String>{};
  for (final part in parts) {
    if (seen.add(part.toLowerCase())) {
      deduped.add(part);
    }
  }
  return deduped.isEmpty ? [trimmed] : deduped;
}
