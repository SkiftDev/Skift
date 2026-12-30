import 'dart:convert';
import 'dart:math' as math;

import '../models/media_track.dart';

/// Persisted lightweight listening event used by [UserTasteProfiler] to learn
/// the listener's genres, top artists, and YouTube Music `RDAMVM` radio seeds.
class ListeningHistoryEntry {
  const ListeningHistoryEntry({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.playedAtMs,
    this.videoId,
    this.artworkUrl = '',
    this.durationSec = 0,
    this.provider = TrackProvider.ytmusic,
    this.album = '',
    this.scId,
    this.serverDbId,
    this.localFilePath = '',
    this.localCoverPath = '',
    this.relativeStreamPath = '',
    this.directStreamUrl = '',
    this.isLosslessAvailable = false,
    this.playCount = 1,
    this.completedCount = 0,
    this.skipCount = 0,
    this.totalListenSec = 0,
  });

  final String trackId;
  final String title;
  final String artist;
  final int playedAtMs;
  final String? videoId;
  final String artworkUrl;
  final int durationSec;
  final TrackProvider provider;
  final String album;
  final int? scId;
  final int? serverDbId;
  final String localFilePath;
  final String localCoverPath;
  final String relativeStreamPath;
  final String directStreamUrl;
  final bool isLosslessAvailable;
  final int playCount;
  final int completedCount;
  final int skipCount;
  final int totalListenSec;

  double get completionRate {
    final total = playCount > 0 ? playCount : 1;
    return (completedCount / total).clamp(0.0, 1.0);
  }

  bool get isNegativelySignaled => skipCount >= 2 && completedCount == 0;

  static final RegExp _ytVideoIdRe = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _scIdFromTrackIdRe = RegExp(r'^sc[:_](\d+)$');

  static String? _inferVideoId(
    TrackProvider provider,
    String trackId,
    String? rawVideoId,
  ) {
    final trimmed = rawVideoId?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    if (provider != TrackProvider.ytmusic) return null;
    var candidate = trackId.trim();
    if (candidate.startsWith('ytm:')) {
      candidate = candidate.substring(4);
    } else if (candidate.startsWith('yt_')) {
      candidate = candidate.substring(3);
    } else if (candidate.startsWith('yt:')) {
      candidate = candidate.substring(3);
    }
    return _ytVideoIdRe.hasMatch(candidate) ? candidate : null;
  }

  static int? _inferScId(
    TrackProvider provider,
    String trackId,
    int? rawScId,
  ) {
    if (rawScId != null && rawScId > 0) return rawScId;
    if (provider != TrackProvider.soundcloud) return null;
    final match = _scIdFromTrackIdRe.firstMatch(trackId.trim());
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  ListeningHistoryEntry copyWith({
    String? title,
    String? artist,
    int? playedAtMs,
    String? videoId,
    String? artworkUrl,
    int? durationSec,
    TrackProvider? provider,
    String? album,
    int? scId,
    int? serverDbId,
    String? localFilePath,
    String? localCoverPath,
    String? relativeStreamPath,
    String? directStreamUrl,
    bool? isLosslessAvailable,
    int? playCount,
    int? completedCount,
    int? skipCount,
    int? totalListenSec,
  }) {
    return ListeningHistoryEntry(
      trackId: trackId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      playedAtMs: playedAtMs ?? this.playedAtMs,
      videoId: videoId ?? this.videoId,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      durationSec: durationSec ?? this.durationSec,
      provider: provider ?? this.provider,
      album: album ?? this.album,
      scId: scId ?? this.scId,
      serverDbId: serverDbId ?? this.serverDbId,
      localFilePath: localFilePath ?? this.localFilePath,
      localCoverPath: localCoverPath ?? this.localCoverPath,
      relativeStreamPath: relativeStreamPath ?? this.relativeStreamPath,
      directStreamUrl: directStreamUrl ?? this.directStreamUrl,
      isLosslessAvailable: isLosslessAvailable ?? this.isLosslessAvailable,
      playCount: playCount ?? this.playCount,
      completedCount: completedCount ?? this.completedCount,
      skipCount: skipCount ?? this.skipCount,
      totalListenSec: totalListenSec ?? this.totalListenSec,
    );
  }

  MediaTrack toMediaTrack() {
    return MediaTrack(
      id: trackId,
      title: title,
      artist: artist,
      album: album,
      provider: provider,
      videoId: _inferVideoId(provider, trackId, videoId),
      scId: _inferScId(provider, trackId, scId),
      serverDbId: serverDbId,
      artworkUrl: artworkUrl,
      localFilePath: localFilePath,
      localCoverPath: localCoverPath,
      relativeStreamPath: relativeStreamPath,
      directStreamUrl: directStreamUrl,
      durationSec: durationSec,
      isLosslessAvailable: isLosslessAvailable,
    );
  }

  Map<String, dynamic> toJson() => {
        'trackId': trackId,
        'title': title,
        'artist': artist,
        'playedAtMs': playedAtMs,
        'videoId': videoId,
        'artworkUrl': artworkUrl,
        'durationSec': durationSec,
        'provider': provider.name,
        if (album.isNotEmpty) 'album': album,
        if (scId != null && scId! > 0) 'scId': scId,
        if (serverDbId != null && serverDbId! > 0) 'serverDbId': serverDbId,
        if (localFilePath.isNotEmpty) 'localFilePath': localFilePath,
        if (localCoverPath.isNotEmpty) 'localCoverPath': localCoverPath,
        if (relativeStreamPath.isNotEmpty)
          'relativeStreamPath': relativeStreamPath,
        if (directStreamUrl.isNotEmpty) 'directStreamUrl': directStreamUrl,
        if (isLosslessAvailable) 'isLosslessAvailable': true,
        if (playCount > 1) 'playCount': playCount,
        if (completedCount > 0) 'completedCount': completedCount,
        if (skipCount > 0) 'skipCount': skipCount,
        if (totalListenSec > 0) 'totalListenSec': totalListenSec,
      };

  factory ListeningHistoryEntry.fromTrack(MediaTrack track, {int? playedAtMs}) {
    return ListeningHistoryEntry(
      trackId: track.id,
      title: track.title,
      artist: track.artist,
      playedAtMs: playedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      videoId: _inferVideoId(track.provider, track.id, track.videoId),
      artworkUrl: track.artworkUrl,
      durationSec: track.durationSec,
      provider: track.provider,
      album: track.album,
      scId: _inferScId(track.provider, track.id, track.scId),
      serverDbId: track.serverDbId,
      localFilePath: track.localFilePath,
      localCoverPath: track.localCoverPath,
      relativeStreamPath: track.relativeStreamPath,
      directStreamUrl: track.directStreamUrl,
      isLosslessAvailable: track.isLosslessAvailable,
    );
  }

  factory ListeningHistoryEntry.fromJson(Map<String, dynamic> json) {
    final provName = (json['provider'] ?? 'ytmusic').toString();
    final prov = TrackProvider.values.firstWhere(
      (p) => p.name == provName,
      orElse: () => TrackProvider.ytmusic,
    );
    final rawTrackId =
        (json['trackId'] ?? json['id'] ?? json['videoId'] ?? '').toString().trim();
    final rawArtwork =
        (json['artworkUrl'] ?? json['artwork'] ?? json['coverUrl'] ?? '')
            .toString();
    final rawPlayedAt = json['playedAtMs'] ?? json['played_at_ms'];
    final rawDuration = json['durationSec'] ?? json['duration_sec'] ?? json['duration'];
    final rawScId = json['scId'] ?? json['sc_id'];
    final parsedScId = rawScId is num
        ? rawScId.round()
        : (rawScId != null ? int.tryParse(rawScId.toString()) : null);
    final rawServerDbId = json['serverDbId'] ?? json['server_db_id'];
    final parsedServerDbId = rawServerDbId is num
        ? rawServerDbId.round()
        : (rawServerDbId != null ? int.tryParse(rawServerDbId.toString()) : null);
    final rawVideoId = (json['videoId'] ?? json['video_id'])?.toString();
    return ListeningHistoryEntry(
      trackId: rawTrackId,
      title: (json['title'] ?? '').toString(),
      artist: (json['artist'] ?? '').toString(),
      playedAtMs: (rawPlayedAt is num) ? rawPlayedAt.round() : 0,
      videoId: _inferVideoId(prov, rawTrackId, rawVideoId),
      artworkUrl: rawArtwork,
      durationSec: (rawDuration is num) ? rawDuration.round() : 0,
      provider: prov,
      album: (json['album'] ?? '').toString(),
      scId: _inferScId(prov, rawTrackId, parsedScId),
      serverDbId: parsedServerDbId,
      localFilePath: (json['localFilePath'] ?? '').toString(),
      localCoverPath: (json['localCoverPath'] ?? '').toString(),
      relativeStreamPath: (json['relativeStreamPath'] ?? '').toString(),
      directStreamUrl: (json['directStreamUrl'] ?? '').toString(),
      isLosslessAvailable: json['isLosslessAvailable'] == true,
      playCount: (json['playCount'] is num)
          ? (json['playCount'] as num).round().clamp(1, 100000)
          : 1,
      completedCount: (json['completedCount'] is num)
          ? (json['completedCount'] as num).round().clamp(0, 100000)
          : 0,
      skipCount: (json['skipCount'] is num)
          ? (json['skipCount'] as num).round().clamp(0, 100000)
          : 0,
      totalListenSec: (json['totalListenSec'] is num)
          ? (json['totalListenSec'] as num).round().clamp(0, 100000000)
          : 0,
    );
  }
}

/// A weighted YouTube Music videoId seed used to drive multi-seed neural
/// `RDAMVM` & `MPTRt_` recommendation graphs.
class WeightedTasteSeed {
  const WeightedTasteSeed({
    required this.videoId,
    required this.weight,
    this.artist = '',
    this.title = '',
    this.isLiked = false,
  });

  final String videoId;
  final double weight;
  final String artist;
  final String title;
  final bool isLiked;
}

/// Snapshot of the user's inferred music taste, enhanced with YouTube Music
/// behavioral affinity signals (play count, completion rate, early-skip
/// suppression, exponential recency decay, and artist-diverse weighted seeds).
class UserTasteProfile {
  const UserTasteProfile({
    this.genres = const [],
    this.artists = const [],
    this.seeds = const [],
    this.weightedSeeds = const [],
    this.artistAffinity = const {},
    this.suppressedVideoIds = const {},
    this.recentHistoryVideoIds = const {},
    this.sig = '',
  });

  final List<String> genres;
  final List<String> artists;
  final List<String> seeds;
  final List<WeightedTasteSeed> weightedSeeds;
  final Map<String, double> artistAffinity;
  final Set<String> suppressedVideoIds;
  final Set<String> recentHistoryVideoIds;
  final String sig;

  bool get isPersonalized =>
      genres.isNotEmpty ||
      artists.isNotEmpty ||
      seeds.isNotEmpty ||
      weightedSeeds.isNotEmpty;

  String get displaySummary {
    final parts = <String>[
      ...genres.take(2),
      if (artists.isNotEmpty) artists.first,
    ];
    return parts.join(' · ');
  }
}

class _GenreRule {
  const _GenreRule(this.name, this.terms);

  final String name;
  final List<String> terms;
}

class _ArtistWeight {
  _ArtistWeight(this.name, this.weight);

  final String name;
  double weight;
}

class _SeedAccum {
  _SeedAccum({
    required this.videoId,
    required this.artist,
    required this.title,
    required this.weight,
    this.isLiked = false,
  });

  final String videoId;
  String artist;
  String title;
  double weight;
  bool isLiked;
}

/// Exact Dart port of Skift Web's genre & listening activity taste profiler
/// (`assets/js/ytmusic-bridge.js` lines 3067-3314).
class UserTasteProfiler {
  const UserTasteProfiler._();

  static final RegExp _videoIdRe = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _artistSplitRe = RegExp(
    r'(?:\s*(?:,|&|/|;)\s*|\s+(?:feat\.?|ft\.?|x|×)\s+)',
    caseSensitive: false,
  );
  static const Set<String> _ignoredArtists = {
    'unknown artist',
    'unknown',
    'youtube music',
    'youtube',
    'various artists',
    'library',
    'local audio',
  };

  static const List<_GenreRule> _genreRules = [
    _GenreRule('EDM', [
      'kygo', 'alan walker', 'martin garrix', 'avicii', 'calvin harris',
      'david guetta', 'tiesto', 'tiësto', 'zedd', 'marshmello', 'skrillex',
      'illenium', 'alok', 'k-391', 'thefatrat', 'unknown brain', 'elektronomia',
      'ncs', 'nocopyrightsounds', 'tobu', 'hardwell', 'armin van buuren',
      'afrojack', 'steve aoki', 'diplo', 'major lazer', 'chainsmokers',
      'clean bandit', 'galantis', 'jonas blue', 'lost frequencies',
      'robin schulz', 'sigala', 'r3hab', 'kshmr', 'don diablo',
      'oliver heldens', 'gryffin', 'said the sky', 'seven lions',
      'porter robinson', 'madeon', 'san holo', 'slushii', 'vicetone',
      'jim yosef', 'deaf kev', 'cartoon', 'ahrix', 'disfigure', 'janji',
      'lensko', 'different heaven', 'retrovision', 'syn cole', 'vluarr',
      'edm', 'future bass', 'melodic dubstep', 'progressive house', 'big room',
      'trance', 'festival mix', 'club mix', 'extended mix', 'dubstep',
      'drum & bass', 'dnb', 'electro',
    ]),
    _GenreRule('Hardstyle', [
      'da tweekaz', 'd-block', 's-te-fan', 'coone', 'sub zero project',
      'headhunterz', 'wildstylez', 'brennan heart', 'ran-d', 'angerfist',
      'sefa', 'rebelion', 'vertile', 'rooler', 'sickmode', 'sound rush',
      'phuture noize', 'b-front', 'hardstyle', 'rawstyle', 'frenchcore',
      'uptempo', 'euphoric',
    ]),
    _GenreRule('House', [
      'fred again', 'fisher', 'dom dolla', 'john summit', 'peggy gou',
      'disclosure', 'rufus du sol', 'anyma', 'meduza', 'james hype',
      'purple disco machine', 'chris lake', 'tech house', 'deep house',
      'melodic house', 'afro house',
    ]),
    _GenreRule('Phonk', [
      'narvent', 'blueberry', 'navjaxx', 'vxllain', 'goldkid', 'auritni',
      'kordhell', 'dvrst', 'interworld', 'lxst cxntury', 'hensomn',
      'playaphonk', 'ghostface playa', 'pharmacist', 'mupp', 'sadfriendd',
      'moon deity', 'shadxwbxrn', 'dxrk', 'hxnry', 'vyrval', 'phonk', 'drift',
      'synthwave', 'darkwave', 'cyberpunk', 'retrowave', 'memphis',
      'brazilian funk', 'montagem',
    ]),
    _GenreRule('OPM', [
      'repablikan', 'cup of joe', 'ben&ben', 'moira dela torre', 'zack tabudlo',
      'sb19', 'bini', 'flow g', 'ex battalion', 'parokya ni edgar',
      'eraserheads', 'silent sanctuary', 'arthur nery', 'tj monterde',
      'december avenue', 'iv of spades', 'adion', 'maki', 'dionela', 'hevon',
      'skusta clee', 'gloc-9', 'kamikazee', 'rivermaya', 'up dharma down',
      'opm', 'tagalog', 'pinoy',
    ]),
    _GenreRule('Pop', [
      'taylor swift', 'ariana grande', 'the weeknd', 'dua lipa',
      'billie eilish', 'olivia rodrigo', 'bruno mars', 'adele', 'ed sheeran',
      'christina perri', 'sia', 'ashe', 'charlie puth', 'shawn mendes',
      'justin bieber', 'katy perry', 'lady gaga', 'rihanna', 'mariah carey',
      'sabrina carpenter', 'chappell roan', 'tate mcrae', 'benson boone',
      'harry styles', 'lana del rey', 'onerepublic', 'maroon 5',
    ]),
    _GenreRule('Hip-Hop', [
      'drake', 'kendrick lamar', 'travis scott', 'eminem', 'kanye west',
      'metro boomin', 'future', '21 savage', 'j. cole', 'juice wrld',
      'xxxtentacion', 'post malone', 'playboi carti', 'lil uzi', 'lil baby',
      'snoop dogg', 'tupac', '2pac', 'central cee', 'yeat', 'don toliver',
      'hip hop', 'rap', 'trap',
    ]),
    _GenreRule('K-Pop', [
      'bts', 'blackpink', 'newjeans', 'twice', 'stray kids', 'aespa', 'ive',
      'le sserafim', 'seventeen', 'enhypen', 'txt', 'jung kook', 'jimin',
      'lisa', 'jennie', 'rosé', 'babymonster', 'illit', 'k-pop', 'kpop',
    ]),
    _GenreRule('J-Pop', [
      'yoasobi', 'ado', 'kenshi yonezu', 'official hige dandism', 'vaundy',
      'fujii kaze', 'aimyon', 'eve', 'creepy nuts', 'radwimps', 'sawano',
      'j-pop', 'jpop', 'anime', 'opening', 'ending',
    ]),
    _GenreRule('R&B', [
      'sza', 'frank ocean', 'daniel caesar', 'brent faiyaz', 'giveon',
      'chris brown', 'usher', 'khalid', 'summer walker', 'bryson tiller',
      'partynextdoor', 'h.e.r.', 'alicia keys', 'r&b', 'soul',
    ]),
    _GenreRule('Rock', [
      'linkin park', 'imagine dragons', 'coldplay', 'arctic monkeys', 'nirvana',
      'metallica', 'bring me the horizon', 'green day', 'paramore',
      'my chemical romance', 'queen', 'ac/dc', 'foo fighters',
      'tears for fears', 'radiohead', 'twenty one pilots', 'rock', 'metal',
      'punk',
    ]),
    _GenreRule('Lo-Fi', [
      'lofi', 'lo-fi', 'chillhop', 'study beats', 'lofi girl', 'ambient',
      'sleep music', 'piano cover',
    ]),
    _GenreRule('Latin', [
      'bad bunny', 'feid', 'karol g', 'j balvin', 'maluma', 'daddy yankee',
      'peso pluma', 'rauw alejandro', 'reggaeton', 'latin',
    ]),
  ];

  /// Builds a weighted [UserTasteProfile] using YouTube Music-aligned
  /// behavioral signals: exponential recency decay (14-day half-life),
  /// logarithmic replay boost, completion-rate bonus, explicit likes, active
  /// session context, early-skip suppression, and artist-diverse seed selection.
  static UserTasteProfile buildProfile({
    required List<ListeningHistoryEntry> history,
    List<ListeningHistoryEntry> likedTracks = const [],
    MediaTrack? currentTrack,
    List<MediaTrack> localLibraryTracks = const [],
    int? nowMs,
  }) {
    final artistWeights = <String, _ArtistWeight>{};
    final genreScores = <String, double>{};
    final seedAccums = <String, _SeedAccum>{};
    final suppressedVideoIds = <String>{};
    final recentHistoryVideoIds = <String>{};
    final likedVideoIds = <String>{
      for (final t in likedTracks)
        if (_videoIdRe.hasMatch((t.videoId ?? '').trim())) t.videoId!.trim(),
    };

    void addSeed(
      String? vid, {
      required double weight,
      String artist = '',
      String title = '',
      bool isLiked = false,
    }) {
      final clean = (vid ?? '').trim();
      if (!_videoIdRe.hasMatch(clean) || weight <= 0) return;
      final existing = seedAccums[clean];
      if (existing != null) {
        existing.weight += weight;
        if (isLiked) existing.isLiked = true;
        if (existing.artist.isEmpty && artist.trim().isNotEmpty) {
          existing.artist = artist.trim();
        }
        if (existing.title.isEmpty && title.trim().isNotEmpty) {
          existing.title = title.trim();
        }
      } else {
        seedAccums[clean] = _SeedAccum(
          videoId: clean,
          artist: artist.trim(),
          title: title.trim(),
          weight: weight,
          isLiked: isLiked,
        );
      }
    }

    void addArtist(String rawArtist, double weight) {
      if (rawArtist.trim().isEmpty || weight <= 0) return;
      final parts = rawArtist
          .split(_artistSplitRe)
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      for (var i = 0; i < parts.length; i++) {
        final p = parts[i];
        final low = p.toLowerCase();
        if (p.length < 2 || p.length > 48 || _ignoredArtists.contains(low)) {
          continue;
        }
        final w = i == 0 ? weight : weight * 0.65;
        final existing = artistWeights[low];
        if (existing != null) {
          existing.weight += w;
        } else {
          artistWeights[low] = _ArtistWeight(p, w);
        }
      }
    }

    void scoreGenresFromText(String text, double weight) {
      final low = text.toLowerCase();
      if (low.isEmpty || weight <= 0) return;
      for (final rule in _genreRules) {
        var hits = 0;
        for (final term in rule.terms) {
          if (term.length <= 3) {
            final escaped = RegExp.escape(term);
            if (RegExp('\\b$escaped\\b', caseSensitive: false).hasMatch(low)) {
              hits++;
            }
          } else if (low.contains(term)) {
            hits++;
          }
        }
        if (hits > 0) {
          final extra = (hits - 1).clamp(0, 2);
          final boost = weight * (1.0 + extra * 0.45);
          genreScores[rule.name] = (genreScores[rule.name] ?? 0.0) + boost;
        }
      }
    }

    final resolvedNowMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    double recencyDecay(int playedAtMs) {
      if (playedAtMs <= 0) return 1.0;
      final ageDays = ((resolvedNowMs - playedAtMs) / 86400000.0).clamp(0.0, 365.0);
      return math.pow(0.5, ageDays / 14.0).toDouble().clamp(0.25, 1.0);
    }

    // 1. Listening History (exponential decay + replay/completion boost + skip penalty)
    final cappedHistory = history.take(80).toList();
    for (var i = 0; i < cappedHistory.length; i++) {
      final h = cappedHistory[i];
      final vid = (h.videoId ?? '').trim();
      final isLiked = vid.isNotEmpty && likedVideoIds.contains(vid);
      if (i < 12 && _videoIdRe.hasMatch(vid)) {
        recentHistoryVideoIds.add(vid);
      }

      if (h.isNegativelySignaled && !isLiked) {
        if (_videoIdRe.hasMatch(vid)) {
          suppressedVideoIds.add(vid);
        }
        continue;
      }

      final timeDecay = recencyDecay(h.playedAtMs);
      final positionFactor = (1.35 - i * 0.018).clamp(0.35, 1.35);
      final replayBoost = 1.0 + 0.55 * math.log(math.max(1, h.playCount));
      final completionBonus = h.completionRate * 0.45;
      final skipPenalty = h.skipCount > 0 && !isLiked
          ? (0.55 * math.min(3, h.skipCount))
          : 0.0;
      final engagement = (replayBoost + completionBonus - skipPenalty).clamp(0.18, 3.2);
      final score = timeDecay * positionFactor * engagement * 1.65;

      addArtist(h.artist, score * 0.9);
      scoreGenresFromText('${h.artist} ${h.title}', score);
      if (h.skipCount == 0 || h.completedCount > 0 || isLiked) {
        addSeed(
          vid,
          weight: score * 1.15,
          artist: h.artist,
          title: h.title,
          isLiked: isLiked,
        );
      }
    }

    // 2. Liked tracks (strong explicit positive signal + guaranteed radio seeds)
    for (var i = 0; i < likedTracks.length && i < 25; i++) {
      final t = likedTracks[i];
      final likeRecency = (1.0 - i * 0.02).clamp(0.65, 1.0);
      addSeed(
        t.videoId,
        weight: 3.6 * likeRecency,
        artist: t.artist,
        title: t.title,
        isLiked: true,
      );
      addArtist(t.artist, 3.5 * likeRecency);
      scoreGenresFromText('${t.artist} ${t.title}', 3.2 * likeRecency);
    }

    // 3. Current active track (immediate session context)
    if (currentTrack != null && !currentTrack.isLive) {
      addSeed(
        currentTrack.videoId,
        weight: 2.5,
        artist: currentTrack.artist,
        title: currentTrack.title,
      );
      addArtist(currentTrack.artist, 2.0);
      scoreGenresFromText('${currentTrack.artist} ${currentTrack.title}', 1.8);
    }

    // 4. Local Music Vault baseline (light weight so local folders inform taste)
    for (final lt in localLibraryTracks.take(25)) {
      addArtist(lt.artist, 0.55);
      scoreGenresFromText('${lt.artist} ${lt.title}', 0.65);
    }

    final genreEntries = genreScores.entries
        .where((e) => e.value >= 1.5)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topGenres = genreEntries.take(3).map((e) => e.key).toList();

    final artistEntries = artistWeights.values.toList()
      ..sort((a, b) => b.weight.compareTo(a.weight));
    final topArtists = artistEntries.take(6).map((e) => e.name).toList();
    final artistAffinity = <String, double>{
      for (final a in artistEntries.take(24)) a.name.toLowerCase(): a.weight,
    };

    // Artist-diverse top-5 seed selection: prefer distinct primary artists first
    // so multi-seed neural radios span the listener's real taste profile.
    final rankedSeeds = seedAccums.values
        .where((s) => !suppressedVideoIds.contains(s.videoId))
        .toList()
      ..sort((a, b) => b.weight.compareTo(a.weight));

    final chosenSeeds = <WeightedTasteSeed>[];
    final seenSeedVids = <String>{};
    final seenSeedArtists = <String>{};

    for (final s in rankedSeeds) {
      if (chosenSeeds.length >= 5) break;
      final primaryArtist = extractArtists(s.artist).firstOrNull?.toLowerCase() ?? '';
      if (primaryArtist.isNotEmpty && !seenSeedArtists.add(primaryArtist)) {
        continue;
      }
      if (seenSeedVids.add(s.videoId)) {
        chosenSeeds.add(
          WeightedTasteSeed(
            videoId: s.videoId,
            weight: s.weight,
            artist: s.artist,
            title: s.title,
            isLiked: s.isLiked,
          ),
        );
      }
    }
    for (final s in rankedSeeds) {
      if (chosenSeeds.length >= 5) break;
      if (seenSeedVids.add(s.videoId)) {
        chosenSeeds.add(
          WeightedTasteSeed(
            videoId: s.videoId,
            weight: s.weight,
            artist: s.artist,
            title: s.title,
            isLiked: s.isLiked,
          ),
        );
      }
    }

    final seeds = chosenSeeds.map((s) => s.videoId).toList(growable: false);
    final sig =
        '${topGenres.take(2).join(',')}|${topArtists.take(3).join(',')}|${seeds.take(4).join(',')}'
            .toLowerCase();

    return UserTasteProfile(
      genres: topGenres,
      artists: topArtists,
      seeds: seeds,
      weightedSeeds: chosenSeeds,
      artistAffinity: artistAffinity,
      suppressedVideoIds: suppressedVideoIds,
      recentHistoryVideoIds: recentHistoryVideoIds,
      sig: sig,
    );
  }

  static String encodeEntries(List<ListeningHistoryEntry> entries) {
    return jsonEncode(entries.map((e) => e.toJson()).toList());
  }

  /// Splits a raw artist string (e.g. `"Kygo feat. Selena Gomez"`) into clean
  /// individual artist names while filtering generic placeholders.
  static List<String> extractArtists(String rawArtist) {
    if (rawArtist.trim().isEmpty) return const [];
    final parts = rawArtist
        .split(_artistSplitRe)
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final out = <String>[];
    final seen = <String>{};
    for (final p in parts) {
      final low = p.toLowerCase();
      if (p.length < 2 || p.length > 48 || _ignoredArtists.contains(low)) {
        continue;
      }
      if (seen.add(low)) {
        out.add(p);
      }
    }
    return out;
  }

  /// Infers the strongest matching genre label for a single track from its
  /// artist and title using the same rules as [buildProfile].
  static String? inferPrimaryGenre(String artist, String title) {
    final low = '$artist $title'.toLowerCase().trim();
    if (low.isEmpty) return null;
    String? bestGenre;
    var bestHits = 0;
    for (final rule in _genreRules) {
      var hits = 0;
      for (final term in rule.terms) {
        if (term.length <= 3) {
          final escaped = RegExp.escape(term);
          if (RegExp('\\b$escaped\\b', caseSensitive: false).hasMatch(low)) {
            hits++;
          }
        } else if (low.contains(term)) {
          hits++;
        }
      }
      if (hits > bestHits) {
        bestHits = hits;
        bestGenre = rule.name;
      }
    }
    return bestGenre;
  }

  static List<ListeningHistoryEntry> decodeEntries(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ListeningHistoryEntry.fromJson)
          .where((e) => e.trackId.isNotEmpty && e.title.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
