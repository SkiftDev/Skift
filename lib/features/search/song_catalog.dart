import '../../core/models/media_track.dart';

enum SongSource {
  all('All sources'),
  device('Device'),
  downloads('Downloads'),
  youtube('YT Music'),
  soundCloud('SoundCloud'),
  lyrics('Saved lyrics');

  const SongSource(this.label);
  final String label;

  bool get streaming => this == youtube || this == soundCloud;
  bool includes(SongSource source) => this == all || this == source;
}

final _separators = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

String searchText(String value) =>
    value.toLowerCase().replaceAll(_separators, ' ').trim();

class SongHit {
  SongHit(this.track, this.source, {this.format = ''})
      : title = searchText(track.title),
        artist = searchText(track.artist),
        album = searchText(track.album);

  final MediaTrack track;
  final SongSource source;
  final String format;
  final String title;
  final String artist;
  final String album;
  late final String metadata = '$title $artist $album';
  late final List<String> words = metadata.split(' ');

  bool sameRecording(SongHit other) {
    if (title.isEmpty ||
        artist.isEmpty ||
        artist == 'unknown artist' ||
        title != other.title ||
        artist != other.artist ||
        track.isLive != other.track.isLive) {
      return false;
    }
    if (track.durationSec > 0 && other.track.durationSec > 0) {
      return (track.durationSec - other.track.durationSec).abs() <= 3;
    }
    return (track.videoId ?? '').isNotEmpty &&
        track.videoId == other.track.videoId;
  }

  bool isPlaying(MediaTrack? current) =>
      current?.provider == track.provider && current?.id == track.id;
}

// Bounded one-edit matching including adjacent transpositions. Do not fuzzy
// match very short terms, where one wrong letter changes most of the word.
bool _near(String term, String word) {
  if (term.length < 4 || (term.length - word.length).abs() > 1) return false;
  final a = term.length <= word.length ? term : word;
  final b = term.length <= word.length ? word : term;
  var i = 0;
  while (i < a.length && a[i] == b[i]) {
    i++;
  }
  if (i == a.length) return true;
  if (a.length != b.length) return a.substring(i) == b.substring(i + 1);
  return a.substring(i + 1) == b.substring(i + 1) ||
      (i + 1 < a.length &&
          a[i] == b[i + 1] &&
          a[i + 1] == b[i] &&
          a.substring(i + 2) == b.substring(i + 2));
}

class SongIndex {
  SongIndex(this.entries);

  final List<SongHit> entries;

  List<SongHit> find(String input, SongSource source, {int? limit}) {
    final query = searchText(input);
    final terms = query.split(' ');
    final ranked = List.generate(4, (_) => <SongHit>[]);
    for (final hit in entries) {
      if (!source.includes(hit.source)) continue;
      if (query.isEmpty || hit.title == query) {
        ranked[0].add(hit);
      } else if (hit.title.startsWith(query)) {
        ranked[1].add(hit);
      } else if (terms.every(hit.metadata.contains)) {
        ranked[2].add(hit);
      } else if (terms.every(
        (term) =>
            hit.metadata.contains(term) ||
            hit.words.any((word) => _near(term, word)),
      )) {
        ranked[3].add(hit);
      }
      if (limit != null && ranked.first.length >= limit) break;
    }
    return ranked
        .expand((bucket) => bucket)
        .take(limit ?? entries.length)
        .toList();
  }
}

class SongGroup {
  SongGroup(SongHit hit) : versions = [hit];
  final List<SongHit> versions;
  SongHit get primary => versions.first;
}

/// Combine ranked catalogs while merging duplicate recordings across sources.
///
/// When [primaryCatalogIndex] and [primaryLeadCount] are provided, the primary
/// catalog's top [primaryLeadCount] hits are emitted before interleaving
/// secondary catalogs so top streaming matches are not buried by covers or
/// remixes from secondary providers.
List<SongGroup> combineSongs(
  List<List<SongHit>> catalogs, {
  required bool hideDuplicates,
  required bool preferLossless,
  int primaryCatalogIndex = -1,
  int primaryLeadCount = 0,
}) {
  final groups = <SongGroup>[];
  final byName = <(String, String), List<SongGroup>>{};
  final seen = <Object>{};

  void addHit(SongHit hit) {
    final track = hit.track;
    final Object key = track.isLocal
        ? (track.localFilePath, track.cueStartMs, track.cueEndMs)
        : (track.provider, track.id);
    if (!seen.add(key)) return;
    final candidates = byName.putIfAbsent((hit.title, hit.artist), () => []);
    SongGroup? match;
    for (final group in candidates) {
      if ((hideDuplicates || group.primary.source != hit.source) &&
          group.versions.every(hit.sameRecording)) {
        match = group;
        break;
      }
    }
    if (match == null) {
      final group = SongGroup(hit);
      candidates.add(group);
      groups.add(group);
    } else {
      final current = match.primary.track;
      final promote = track.isLocal &&
          (!current.isLocal ||
              (preferLossless &&
                  track.isLosslessAvailable &&
                  !current.isLosslessAvailable));
      if (promote) {
        match.versions.insert(0, hit);
      } else {
        match.versions.add(hit);
      }
    }
  }

  final hasLead = primaryLeadCount > 0 &&
      primaryCatalogIndex >= 0 &&
      primaryCatalogIndex < catalogs.length;
  if (hasLead) {
    final primary = catalogs[primaryCatalogIndex];
    final leadEnd =
        primaryLeadCount < primary.length ? primaryLeadCount : primary.length;
    for (var i = 0; i < leadEnd; i++) {
      addHit(primary[i]);
    }
  }

  final count =
      catalogs.fold(0, (n, list) => n > list.length ? n : list.length);
  for (var i = 0; i < count; i++) {
    for (var c = 0; c < catalogs.length; c++) {
      final list = catalogs[c];
      if (i >= list.length) continue;
      if (hasLead && c == primaryCatalogIndex && i < primaryLeadCount) {
        continue;
      }
      addHit(list[i]);
    }
  }
  return groups;
}
