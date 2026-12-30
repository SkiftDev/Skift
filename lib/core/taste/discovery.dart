import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/home_feed.dart';
import '../models/media_track.dart';
import '../stats/listening_stats_service.dart';
import 'user_taste_profiler.dart';

enum SmartRule {
  forgotten('Forgotten favorites', 'Liked and unplayed for 60 days'),
  repeat('On repeat', 'Played through at least twice in the last 7 days'),
  lossless('Audiophile collection', 'Lossless tracks on this device'),
  night('Late-night rotation', 'Played at least twice between 10 PM and 4 AM'),
  fresh('Fresh finds', 'Liked or downloaded in the last 30 days'),
  offline('Offline essentials', 'Liked songs available on this device'),
  deep('Deep cuts', 'Rarely played tracks by your favorite artists');

  const SmartRule(this.title, this.description);
  final String title;
  final String description;
}

class SmartList {
  const SmartList(
    this.id,
    this.name,
    this.rule, {
    this.artist = '',
    this.offlineOnly = false,
  });
  final String id;
  final String name;
  final SmartRule rule;
  final String artist;
  final bool offlineOnly;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'rule': rule.name,
        'artist': artist,
        'offline': offlineOnly,
      };

  factory SmartList.fromJson(Map<String, dynamic> value) => SmartList(
        value['id'] as String,
        value['name'] as String,
        SmartRule.values.byName(value['rule'] as String),
        artist: value['artist'] as String? ?? '',
        offlineOnly: value['offline'] == true,
      );
}

String artistKey(String artist) =>
    artist.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

Set<String> artistKeys(String credit) => {
      if (credit.trim().isNotEmpty) artistKey(credit),
      ...UserTasteProfiler.extractArtists(credit).map(artistKey),
    };

enum FeedbackChoice { more, less, exclude }

class TrackFeedback {
  const TrackFeedback(this.artist, this.title, this.choice);
  final String artist;
  final String title;
  final FeedbackChoice choice;
  Map<String, dynamic> toJson() =>
      {'artist': artist, 'title': title, 'choice': choice.name};
}

class Discovery {
  const Discovery({
    this.balance = 50,
    this.adaptive = true,
    this.private = false,
    this.hidden = const {},
    this.feedback = const {},
    this.lists = const [],
  });

  final int balance;
  final bool adaptive;
  final bool private;
  final Map<String, String> hidden;
  final Map<String, TrackFeedback> feedback;
  final List<SmartList> lists;

  bool hides(String artist) =>
      hidden.isNotEmpty && artistKeys(artist).any(hidden.containsKey);
  bool learns(String id, String artist) =>
      !hides(artist) && feedback[id]?.choice != FeedbackChoice.exclude;
  bool get customRanking =>
      balance != 50 || hidden.isNotEmpty || feedback.isNotEmpty;

  Discovery copyWith({
    int? balance,
    bool? adaptive,
    bool? private,
    Map<String, String>? hidden,
    Map<String, TrackFeedback>? feedback,
    List<SmartList>? lists,
  }) =>
      Discovery(
        balance: balance ?? this.balance,
        adaptive: adaptive ?? this.adaptive,
        private: private ?? this.private,
        hidden: hidden ?? this.hidden,
        feedback: feedback ?? this.feedback,
        lists: lists ?? this.lists,
      );

  // Private listening always ends on restart or account change.
  String encode() => jsonEncode({
        'balance': balance,
        'adaptive': adaptive,
        'hidden': hidden,
        'feedback': feedback,
        'lists': lists,
      });

  factory Discovery.decode(String? raw) {
    if (raw == null) return const Discovery();
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final feedback = <String, TrackFeedback>{};
      for (final entry in (data['feedback'] as Map).entries) {
        final value = entry.value;
        if (value is! Map ||
            value['title'] is! String ||
            value['artist'] is! String) {
          continue;
        }
        final choice = FeedbackChoice.values
            .where((e) => e.name == value['choice'])
            .firstOrNull;
        if (choice != null) {
          feedback[entry.key as String] = TrackFeedback(
            value['artist'] as String,
            value['title'] as String,
            choice,
          );
        }
      }
      final lists = <SmartList>[];
      for (final value
          in (data['lists'] as List).whereType<Map<String, dynamic>>()) {
        try {
          lists.add(SmartList.fromJson(value));
        } catch (_) {
          // A rule from a newer app should not hide the other lists.
        }
      }
      return Discovery(
        balance: (data['balance'] as int).clamp(0, 100),
        adaptive: data['adaptive'] != false,
        hidden: Map<String, String>.from(data['hidden'] as Map),
        feedback: feedback,
        lists: lists,
      );
    } catch (_) {
      return const Discovery();
    }
  }
}

class DiscoveryController extends StateNotifier<Discovery> {
  DiscoveryController(String owner)
      : _key = '$prefix${Uri.encodeComponent(owner)}',
        super(const Discovery()) {
    ready = _load();
  }
  static const prefix = 'skift_discovery_v1.';
  final String _key;
  late final Future<void> ready;
  static int _generation = 0;
  final int _created = _generation;
  SharedPreferences? _prefs;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || _generation != _created) return;
    _prefs = prefs;
    state = Discovery.decode(prefs.getString(_key))
        .copyWith(private: state.private);
  }

  static Future<void> clearAll(SharedPreferences prefs) async {
    _generation++;
    for (final key in prefs.getKeys().where((key) => key.startsWith(prefix))) {
      await prefs.remove(key);
    }
  }

  Future<void> _change(Discovery Function(Discovery) change) async {
    if (_prefs == null) await ready;
    if (!mounted || _created != _generation) return;
    final previous = state;
    final next = change(state);
    state = next;
    try {
      if (!await _prefs!.setString(_key, next.encode())) {
        throw StateError('Could not save discovery settings.');
      }
    } catch (_) {
      if (mounted && identical(state, next)) state = previous;
      rethrow;
    }
  }

  void privateMode(bool enabled) => state = state.copyWith(private: enabled);
  Future<void> setAdaptive(bool value) =>
      _change((s) => s.copyWith(adaptive: value));
  Future<void> setBalance(int value) =>
      _change((s) => s.copyWith(balance: value.clamp(0, 100)));
  Future<void> rate(MediaTrack track, FeedbackChoice choice) => _change((s) {
        final next = Map.of(s.feedback);
        if (next[track.id]?.choice == choice) {
          next.remove(track.id);
        } else {
          next[track.id] = TrackFeedback(track.artist, track.title, choice);
        }
        return s.copyWith(feedback: next);
      });
  Future<void> resetTrack(String id) =>
      _change((s) => s.copyWith(feedback: Map.of(s.feedback)..remove(id)));
  Future<void> toggleArtist(String artist) => _change((s) {
        final key = artistKey(artist);
        final hidden = Map.of(s.hidden);
        if (hidden.remove(key) == null && key.isNotEmpty) {
          hidden[key] = artist.trim();
        }
        return s.copyWith(hidden: hidden);
      });
  Future<void> saveList(SmartList list) => _change(
        (s) => s.copyWith(
          lists: [
            list,
            ...s.lists.where((item) => item.id != list.id),
          ],
        ),
      );
  Future<void> deleteList(String id) => _change(
        (s) => s.copyWith(lists: s.lists.where((e) => e.id != id).toList()),
      );
}

/// Only ranks recommendations. Explicit searches, playlists and downloads
/// keep their original order and remain available even for hidden artists.
class DiscoveryRanker {
  DiscoveryRanker(
    this.settings,
    UserTasteProfile profile, {
    List<ListeningPlayEvent> events = const [],
    List<ListeningHistoryEntry> history = const [],
    DateTime? now,
  }) {
    for (final name in profile.artists) {
      familiar.addAll(artistKeys(name));
    }
    for (final vote in settings.feedback.values) {
      if (vote.choice == FeedbackChoice.exclude) continue;
      final direction = vote.choice == FeedbackChoice.more ? 1 : -1;
      for (final artist in artistKeys(vote.artist)) {
        artists[artist] = (artists[artist] ?? 0) + direction;
      }
      final genre =
          UserTasteProfiler.inferPrimaryGenre(vote.artist, vote.title);
      if (genre != null) genres[genre] = (genres[genre] ?? 0) + direction;
    }
    if (!settings.adaptive || settings.private) return;
    final clock = now ?? DateTime.now();
    final window = ListeningStatsFormatter.windowNameForHour(clock.hour);
    for (final e in events) {
      if (ListeningStatsState.isRadioEvent(e) ||
          !settings.learns(e.trackId, e.artist)) {
        continue;
      }
      final stamp = DateTime.fromMillisecondsSinceEpoch(e.playedAtMs);
      final age = clock.difference(stamp);
      if (age.isNegative || age.inDays >= 30) continue;
      if (e.listenedSec < 45 &&
          (e.durationSec < 15 || e.listenedSec < e.durationSec * .6)) {
        continue;
      }
      if (age.inHours < 24) {
        _repeats.update(e.trackId, (n) => n + 1, ifAbsent: () => 1);
      }
      final same =
          ListeningStatsFormatter.windowNameForHour(stamp.hour) == window;
      final weight = (age.inDays < 7 ? 1.0 : .5) * (same ? 2 : 1);
      for (final key in artistKeys(e.artist)) {
        _affinity.update(key, (v) => v + weight, ifAbsent: () => weight);
        if (same) _inWindow.update(key, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    for (final item in history) {
      final age = clock
          .difference(DateTime.fromMillisecondsSinceEpoch(item.playedAtMs));
      if (age.isNegative ||
          age.inDays >= 30 ||
          !settings.learns(item.trackId, item.artist)) {
        continue;
      }
      if (item.skipCount >= 2 && item.skipCount > item.completedCount) {
        _skipped.add(item.trackId);
      }
    }
  }

  final Discovery settings;
  final _affinity = <String, double>{};
  final _inWindow = <String, int>{};
  final _repeats = <String, int>{};
  final _skipped = <String>{};
  bool get active =>
      settings.customRanking ||
      _affinity.isNotEmpty ||
      _skipped.isNotEmpty ||
      _repeats.isNotEmpty;
  final familiar = <String>{};
  final artists = <String, int>{};
  final genres = <String, int>{};

  ({double score, List<String> reasons}) explain(MediaTrack t) {
    final reasons = <String>[];
    if (settings.hides(t.artist)) {
      return (
        score: -100.0,
        reasons: [
          'This artist is hidden from recommendations. You can still play them directly.',
        ]
      );
    }
    final keys = artistKeys(t.artist);
    final known = keys.any(familiar.contains);
    final choice = settings.feedback[t.id]?.choice;
    final vote = keys.fold<int>(0, (sum, k) => sum + (artists[k] ?? 0)).sign;
    final genre = genres.isEmpty
        ? null
        : UserTasteProfiler.inferPrimaryGenre(t.artist, t.title);
    final style = (genres[genre] ?? 0).sign;
    var score = 0.0;
    // Direct feedback wins. Avoid multiplying the boost for collaborations.
    if (choice == null && vote == 0) {
      if (_skipped.contains(t.id)) {
        score -= 8;
        reasons.add('You often skip this song early.');
      } else if ((_repeats[t.id] ?? 0) >= 2) {
        score -= 6;
        reasons.add(
          'You played this several times in the last day, so it moves down for variety.',
        );
      } else {
        var best = 0.0;
        var timely = false;
        for (final key in keys) {
          final weight = _affinity[key] ?? 0;
          if (weight > best) best = weight;
          if ((_inWindow[key] ?? 0) >= 2) timely = true;
        }
        if (best > 0) {
          score += best.clamp(0.0, 6.0);
          reasons.add(
            timely
                ? 'You often listen to this artist around this time of day.'
                : 'You spent time listening to this artist recently.',
          );
        }
      }
    }
    if (choice == FeedbackChoice.exclude) {
      reasons.add('This song does not train your taste profile.');
    } else if (choice != null) {
      score += choice == FeedbackChoice.more ? 24 : -24;
      reasons.add(
        choice == FeedbackChoice.more
            ? 'You asked for more like this.'
            : 'You asked for less like this.',
      );
    }
    if (vote != 0) {
      score += vote * 12;
      reasons.add(
        vote > 0
            ? 'Your feedback favors this artist.'
            : 'Your feedback lowers this artist’s rank.',
      );
    }
    if (style != 0) {
      score += style * 5;
      reasons.add(
        'Your feedback ${style > 0 ? 'favors' : 'limits'} similar ${genre!} tracks.',
      );
    }
    if (known) reasons.add('This artist is in your listening profile.');
    if (settings.balance != 50 && familiar.isNotEmpty) {
      score += (known ? -1 : 1) * (settings.balance - 50) / 5;
      reasons.add(
        'Your discovery setting favors ${settings.balance < 50 ? 'familiar' : 'less familiar'} artists.',
      );
    }
    if (reasons.isEmpty) {
      reasons.add('No personal ranking adjustment applies to this song.');
    }
    return (score: score, reasons: reasons);
  }

  List<T> _rank<T>(List<T> items, MediaTrack? Function(T) track) {
    if (!active) return items;
    final ranked = <({T item, double score, int index})>[];
    for (final (index, item) in items.indexed) {
      final t = track(item);
      if (t != null && settings.hides(t.artist)) continue;
      final boost = t == null ? 0.0 : explain(t).score;
      ranked.add((item: item, score: boost - index, index: index));
    }
    ranked.sort((a, b) {
      final order = b.score.compareTo(a.score);
      return order != 0 ? order : a.index.compareTo(b.index);
    });
    return [for (final row in ranked) row.item];
  }

  List<MediaTrack> rank(List<MediaTrack> tracks) => _rank(tracks, (t) => t);
  MusicShelf shelf(MusicShelf s) => MusicShelf(
        title: s.title,
        subtitle: s.subtitle,
        layout: s.layout,
        moreBrowseId: s.moreBrowseId,
        tracks: rank(s.tracks),
        items: _rank(
          s.items
              .where(
                (item) =>
                    item.kind != YtmHomeItemKind.artist ||
                    !settings.hides(item.title),
              )
              .toList(),
          (item) => item.track,
        ),
      );

  final _feeds = Expando<PulseFeedData>();

  PulseFeedData feed(PulseFeedData f) {
    if (!active || f.isOffline) return f;
    return _feeds[f] ??= PulseFeedData(
      ytmShelves: f.ytmShelves.map(shelf).where((s) => s.hasContent).toList(),
      soundCloudTrending: rank(f.soundCloudTrending),
      soundCloudShelves:
          f.soundCloudShelves.map(shelf).where((s) => s.hasContent).toList(),
      serverVaultTracks: f.serverVaultTracks,
      isFromLiveServer: f.isFromLiveServer,
      statusBanner: f.statusBanner,
      personalized: f.personalized,
      tasteSummary: f.tasteSummary,
      listenAgainTracks: rank(f.listenAgainTracks),
      source: f.source,
      ytmHomeChips: f.ytmHomeChips,
      ytmContinuationToken: f.ytmContinuationToken,
      ytmVisitorData: f.ytmVisitorData,
    );
  }
}
