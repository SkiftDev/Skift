import 'home_feed.dart';
import 'media_track.dart';

/// Regional / language categories users can hide from YouTube Music discovery
/// shelves on the Home screen.
enum YtmHiddenRegion {
  indian(
    id: 'indian',
    countryCode: 'IN',
    label: 'Indian',
    subtitle: 'Hindi, Bollywood, Punjabi, Tamil, Telugu, Desi & Indic scripts',
    keywords: <String>[
      'bollywood',
      'hindi',
      'punjabi',
      'tamil',
      'telugu',
      'desi',
      'bhojpuri',
      'malayalam',
      'kannada',
      'marathi',
      'bengali',
      'gujarati',
      'haryanvi',
      't-series',
      'tseries',
      'zee music',
      'saregama',
      'tips official',
      'yrf',
      'sony music india',
      'speed records',
      'indian',
      'india',
      'qawwali',
      'bhajan',
      'ghazal',
      'lofi india',
      'kollywood',
      'tollywood',
    ],
    scriptPattern: r'[\u0900-\u0DFF]',
  ),
  arabic(
    id: 'arabic',
    countryCode: 'SA',
    label: 'Arabic',
    subtitle: 'Arabic pop, Shaabi, Rai, Gulf & Arabic script',
    keywords: <String>[
      'arabic',
      'arab',
      'habibi',
      'shaabi',
      'mahraganat',
      'khaliji',
      'egyptian',
      'lebanese',
      'maghreb',
    ],
    scriptPattern: r'[\u0600-\u06FF]',
  ),
  turkish(
    id: 'turkish',
    countryCode: 'TR',
    label: 'Turkish',
    subtitle: 'Türkçe pop, Anadolu, Arabesk & Turkish artists',
    keywords: <String>[
      'turkish',
      'türkçe',
      'turkce',
      'türkiye',
      'turkiye',
      'arabesk',
      'anadolu',
      'netd müzik',
      'netd muzik',
    ],
  ),
  russian(
    id: 'russian',
    countryCode: 'RU',
    label: 'Russian / CIS',
    subtitle: 'Russian pop, rap, phonk/CIS & Cyrillic script',
    keywords: <String>[
      'russian',
      'russia',
      'россия',
      'русский',
      'хиты',
    ],
    scriptPattern: r'[\u0400-\u04FF]',
  ),
  indonesian(
    id: 'indonesian',
    countryCode: 'ID',
    label: 'Indonesian / Malay',
    subtitle: 'Dangdut, Koplo, Lagu Indonesia & Malay pop',
    keywords: <String>[
      'indonesian',
      'indonesia',
      'dangdut',
      'koplo',
      'lagu',
      'malay',
      'malaysia',
      'campursari',
    ],
  ),
  filipino(
    id: 'filipino',
    countryCode: 'PH',
    label: 'Filipino / OPM',
    subtitle: 'OPM, Tagalog, Pinoy & Filipino hits',
    keywords: <String>[
      'opm',
      'tagalog',
      'pinoy',
      'filipino',
      'philippines',
      'hugot',
      'bisaya',
      'p-pop',
    ],
  ),
  kpop(
    id: 'kpop',
    countryCode: 'KR',
    label: 'K-Pop / Korean',
    subtitle: 'K-Pop, K-Hip-Hop, K-Drama OST & Hangul script',
    keywords: <String>[
      'k-pop',
      'kpop',
      'korean',
      'k-drama',
      'kdrama',
      'k-hiphop',
      'k-r&b',
    ],
    scriptPattern: r'[\uAC00-\uD7AF\u1100-\u11FF]',
  ),
  jpop(
    id: 'jpop',
    countryCode: 'JP',
    label: 'J-Pop / Japanese',
    subtitle: 'J-Pop, J-Rock, Anime & Japanese scripts',
    keywords: <String>[
      'j-pop',
      'jpop',
      'japanese',
      'j-rock',
      'jrock',
      'vocaloid',
      'enka',
    ],
    scriptPattern: r'[\u3040-\u30FF]',
  ),
  cpop(
    id: 'cpop',
    countryCode: 'CN',
    label: 'C-Pop / Chinese',
    subtitle: 'Mandopop, Cantopop, Chinese & CJK scripts',
    keywords: <String>[
      'c-pop',
      'cpop',
      'mandopop',
      'cantopop',
      'chinese',
      'guofeng',
    ],
    scriptPattern: r'[\u4E00-\u9FFF]',
  ),
  latin(
    id: 'latin',
    countryCode: 'MX',
    label: 'Latin / Reggaeton',
    subtitle: 'Reggaeton, Bachata, Banda, Corrido & Sertanejo',
    keywords: <String>[
      'reggaeton',
      'bachata',
      'cumbia',
      'corrido',
      'corridos',
      'sertanejo',
      'banda',
      'latin',
      'latino',
      'urbano',
      'funk brasil',
      'pagode',
    ],
  ),
  afrobeats(
    id: 'afrobeats',
    countryCode: 'NG',
    label: 'Afrobeats / African',
    subtitle: 'Afrobeats, Amapiano, Naija & Afropop',
    keywords: <String>[
      'afrobeats',
      'afrobeat',
      'amapiano',
      'afropop',
      'naija',
      'bongo flava',
      'highlife',
    ],
  ),
  vietnamese(
    id: 'vietnamese',
    countryCode: 'VN',
    label: 'Vietnamese',
    subtitle: 'V-Pop, Vinahouse, Nhạc Trẻ & Vietnamese hits',
    keywords: <String>[
      'v-pop',
      'vpop',
      'vietnamese',
      'vietnam',
      'vinahouse',
      'nhạc',
      'nhac',
    ],
  ),
  thai(
    id: 'thai',
    countryCode: 'TH',
    label: 'Thai',
    subtitle: 'T-Pop, Luk Thung & Thai script',
    keywords: <String>[
      't-pop',
      'tpop',
      'thai',
      'thailand',
      'luk thung',
    ],
    scriptPattern: r'[\u0E00-\u0E7F]',
  );

  const YtmHiddenRegion({
    required this.id,
    required this.countryCode,
    required this.label,
    required this.subtitle,
    required this.keywords,
    this.scriptPattern,
  });

  final String id;
  final String countryCode;
  final String label;
  final String subtitle;
  final List<String> keywords;
  final String? scriptPattern;

  static YtmHiddenRegion? fromId(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.id == normalized) return value;
    }
    return null;
  }

  static Set<YtmHiddenRegion> fromIds(Iterable<String> ids) {
    final result = <YtmHiddenRegion>{};
    for (final raw in ids) {
      final parsed = fromId(raw);
      if (parsed != null) result.add(parsed);
    }
    return result;
  }
}

final Map<YtmHiddenRegion, RegExp> _scriptRegexCache =
    <YtmHiddenRegion, RegExp>{
  for (final r in YtmHiddenRegion.values)
    if (r.scriptPattern != null) r: RegExp(r.scriptPattern!),
};

final Map<YtmHiddenRegion, List<RegExp>> _keywordRegexCache =
    <YtmHiddenRegion, List<RegExp>>{
  for (final r in YtmHiddenRegion.values)
    r: r.keywords
        .map(
          (kw) => RegExp(
            '(^|[^a-z0-9])${RegExp.escape(kw.toLowerCase())}([^a-z0-9]|\$)',
            caseSensitive: false,
          ),
        )
        .toList(growable: false),
};

/// Returns `true` if [rawText] matches any selected [hiddenRegions] preset
/// or user-supplied [customKeywords].
bool shouldHideYtmText(
  String rawText, {
  required Set<YtmHiddenRegion> hiddenRegions,
  List<String> customKeywords = const <String>[],
}) {
  if (rawText.trim().isEmpty) return false;
  if (hiddenRegions.isEmpty && customKeywords.isEmpty) return false;

  final lower = rawText.toLowerCase();

  for (final region in hiddenRegions) {
    final scriptRx = _scriptRegexCache[region];
    if (scriptRx != null && scriptRx.hasMatch(rawText)) {
      return true;
    }
    final kwList = _keywordRegexCache[region];
    if (kwList != null) {
      for (final rx in kwList) {
        if (rx.hasMatch(lower)) return true;
      }
    }
  }

  for (final kw in customKeywords) {
    final clean = kw.trim().toLowerCase();
    if (clean.isEmpty) continue;
    if (lower.contains(clean)) return true;
  }

  return false;
}

/// Returns `true` if [track] should be hidden based on title, artist, or album.
bool shouldHideYtmTrack(
  MediaTrack track, {
  required Set<YtmHiddenRegion> hiddenRegions,
  List<String> customKeywords = const <String>[],
}) {
  if (hiddenRegions.isEmpty && customKeywords.isEmpty) return false;
  final combined = '${track.title} ${track.artist} ${track.album}';
  return shouldHideYtmText(
    combined,
    hiddenRegions: hiddenRegions,
    customKeywords: customKeywords,
  );
}

/// Returns `true` if a [YtmHomeCardItem] should be hidden.
bool shouldHideYtmCardItem(
  YtmHomeCardItem item, {
  required Set<YtmHiddenRegion> hiddenRegions,
  List<String> customKeywords = const <String>[],
}) {
  if (hiddenRegions.isEmpty && customKeywords.isEmpty) return false;
  final trackText = item.track != null
      ? '${item.track!.title} ${item.track!.artist} ${item.track!.album}'
      : '';
  final combined = '${item.title} ${item.subtitle} $trackText';
  return shouldHideYtmText(
    combined,
    hiddenRegions: hiddenRegions,
    customKeywords: customKeywords,
  );
}

/// Filters a YouTube Music [MusicShelf], removing matching tracks/items or the
/// entire shelf if its own heading matches a hidden region/keyword.
MusicShelf filterYtmShelf(
  MusicShelf shelf, {
  required Set<String> hiddenRegionIds,
  List<String> customKeywords = const <String>[],
}) {
  if (hiddenRegionIds.isEmpty && customKeywords.isEmpty) return shelf;
  final hiddenRegions = YtmHiddenRegion.fromIds(hiddenRegionIds);
  if (hiddenRegions.isEmpty && customKeywords.isEmpty) return shelf;

  if (shouldHideYtmText(
    '${shelf.title} ${shelf.subtitle}',
    hiddenRegions: hiddenRegions,
    customKeywords: customKeywords,
  )) {
    return MusicShelf(
      title: shelf.title,
      subtitle: shelf.subtitle,
      tracks: const <MediaTrack>[],
      items: const <YtmHomeCardItem>[],
      layout: shelf.layout,
      moreBrowseId: shelf.moreBrowseId,
    );
  }

  final tracks = shelf.tracks
      .where(
        (t) => !shouldHideYtmTrack(
          t,
          hiddenRegions: hiddenRegions,
          customKeywords: customKeywords,
        ),
      )
      .toList(growable: false);

  final items = shelf.items
      .where(
        (it) => !shouldHideYtmCardItem(
          it,
          hiddenRegions: hiddenRegions,
          customKeywords: customKeywords,
        ),
      )
      .toList(growable: false);

  return MusicShelf(
    title: shelf.title,
    subtitle: shelf.subtitle,
    tracks: tracks,
    items: items,
    layout: shelf.layout,
    moreBrowseId: shelf.moreBrowseId,
  );
}
