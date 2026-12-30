/// Upgrades low-resolution music artwork URLs (YouTube Music, YouTube video
/// thumbnails, SoundCloud, iTunes, Deezer) to crisp high-DPI variants and
/// builds ordered fallback candidate chains for resilient loading.
class ArtworkUrlResolver {
  const ArtworkUrlResolver._();

  static final RegExp _googleSizeRe = RegExp(r'=(?:w\d+-h\d+|s\d+)[^?&#]*');
  static final RegExp _ytimgRe = RegExp(
    r'^https?://(?:i\d*|img)\.(?:ytimg|youtube)\.com/vi(?:_webp)?/([A-Za-z0-9_-]{11})/([^?#]+)',
    caseSensitive: false,
  );
  static final RegExp _ytLetterboxedFileRe = RegExp(
    r'^(?:sddefault|hqdefault|default|[0-3])\.(?:jpg|jpeg|webp)$',
    caseSensitive: false,
  );

  /// True when [url] is a landscape YouTube video thumbnail (`i.ytimg.com/vi/...`).
  static bool isYoutubeVideoThumb(String url) =>
      _ytimgRe.hasMatch(url.trim());

  /// True when [url] is a 4:3 YouTube thumbnail variant (`sddefault`, `hqdefault`,
  /// `default`, `0..3`) that has baked-in black letterbox bars at top and bottom.
  static bool isLetterboxedYoutubeThumb(String url) {
    final match = _ytimgRe.firstMatch(url.trim());
    if (match == null) return false;
    final fileName = match.group(2) ?? '';
    return _ytLetterboxedFileRe.hasMatch(fileName);
  }
  static final RegExp _itunesSizeRe = RegExp(
    r'/\d+x\d+bb\.(jpg|jpeg|png|webp)(?=$|\?)',
    caseSensitive: false,
  );
  static final RegExp _deezerSizeRe = RegExp(
    r'/\d+x\d+(?:-[0-9a-f-]+)?\.(jpg|jpeg|png|webp)(?=$|\?)',
    caseSensitive: false,
  );

  static const List<String> _scLowResVariants = [
    '-original.',
    '-t500x500.',
    '-crop.',
    '-t300x300.',
    '-t200x200.',
    '-t120x120.',
    '-t67x67.',
    '-large.',
    '-badge.',
    '-small.',
    '-tiny.',
    '-mini.',
  ];

  /// Returns the single best high-resolution URL for [rawUrl].
  static String upgradePrimary(String rawUrl) {
    final candidates = candidatesFor(rawUrl);
    return candidates.isEmpty ? rawUrl.trim() : candidates.first;
  }

  /// Returns an ordered, deduplicated list of artwork URLs from sharpest to
  /// safest fallback.
  ///
  /// When [maxTargetPx] is provided (`<= 192` for list thumbnails, `<= 384` for
  /// medium cards), Google CDN URLs select appropriately sized variants first
  /// (`=w256-h256-l90-rj` / `=w544-h544-l90-rj`) instead of `1200x1200` blobs,
  /// preventing connection saturation when dozens of covers load concurrently.
  static List<String> candidatesFor(String rawUrl, {int? maxTargetPx}) {
    var trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.startsWith('//')) {
      trimmed = 'https:$trimmed';
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return [trimmed];
    }

    final out = <String>[];
    void addUnique(String candidate) {
      final clean = candidate.trim();
      if (clean.isNotEmpty && !out.contains(clean)) {
        out.add(clean);
      }
    }

    final lower = trimmed.toLowerCase();

    // 1. Google / YouTube Music CDN (lh3..lh6.googleusercontent.com, yt3.ggpht.com)
    if (lower.contains('googleusercontent.com') ||
        lower.contains('ggpht.com')) {
      if (_googleSizeRe.hasMatch(trimmed)) {
        if (maxTargetPx != null && maxTargetPx <= 192) {
          addUnique(
            trimmed.replaceFirst(_googleSizeRe, '=w256-h256-l90-rj'),
          );
          addUnique(
            trimmed.replaceFirst(_googleSizeRe, '=w544-h544-l90-rj'),
          );
        } else if (maxTargetPx != null && maxTargetPx <= 384) {
          addUnique(
            trimmed.replaceFirst(_googleSizeRe, '=w544-h544-l90-rj'),
          );
        } else {
          addUnique(
            trimmed.replaceFirst(_googleSizeRe, '=w1200-h1200-l95-rj'),
          );
          addUnique(
            trimmed.replaceFirst(_googleSizeRe, '=w544-h544-l90-rj'),
          );
        }
      }
      addUnique(trimmed);
      return out;
    }

    // 2. YouTube video thumbnails (`i.ytimg.com/vi/<id>/...`) — strip `?sqp=`
    //    downscaler params and cascade maxresdefault (1280x720) -> sddefault
    //    (640x480) -> hqdefault (480x360) -> original URL.
    final ytMatch = _ytimgRe.firstMatch(trimmed);
    if (ytMatch != null) {
      final videoId = ytMatch.group(1)!;
      addUnique('https://i.ytimg.com/vi/$videoId/maxresdefault.jpg');
      addUnique('https://i.ytimg.com/vi/$videoId/sddefault.jpg');
      addUnique('https://i.ytimg.com/vi/$videoId/hqdefault.jpg');
      addUnique(trimmed);
      return out;
    }

    // 3. SoundCloud CDN (`sndcdn.com`) — upgrade 100x100 `-large.` and tiny
    //    thumbs to `-t500x500.`.
    if (lower.contains('sndcdn.com')) {
      for (final variant in _scLowResVariants) {
        if (trimmed.contains(variant)) {
          addUnique(trimmed.replaceFirst(variant, '-t500x500.'));
          break;
        }
      }
      addUnique(trimmed);
      return out;
    }

    // 4. Apple / iTunes (`mzstatic.com`) — upgrade 100x100 / 600x600 to 1000x1000.
    if (lower.contains('mzstatic.com') && _itunesSizeRe.hasMatch(trimmed)) {
      addUnique(trimmed.replaceFirst(_itunesSizeRe, '/1000x1000bb.jpg'));
      addUnique(trimmed.replaceFirst(_itunesSizeRe, '/600x600bb.jpg'));
      addUnique(trimmed);
      return out;
    }

    // 5. Deezer (`dzcdn.net`) — upgrade 56/250/500 to 1000x1000.
    if (lower.contains('dzcdn.net') && _deezerSizeRe.hasMatch(trimmed)) {
      addUnique(
        trimmed.replaceFirst(_deezerSizeRe, '/1000x1000-000000-80-0-0.jpg'),
      );
      addUnique(trimmed);
      return out;
    }

    addUnique(trimmed);
    return out;
  }
}
