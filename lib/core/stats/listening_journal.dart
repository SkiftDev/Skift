import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'listening_stats_service.dart';

String playKey(ListeningPlayEvent event) =>
    '${event.playedAtMs}.${event.trackId}';

class JournalEntry {
  const JournalEntry(this.play, {this.note = '', this.mood = ''});
  final ListeningPlayEvent play;
  final String note;
  final String mood;

  bool get saved => note.isNotEmpty || mood.isNotEmpty;
  DateTime get date => DateTime.fromMillisecondsSinceEpoch(play.playedAtMs);
  Map<String, dynamic> toJson() => {
        'play': play.toJson(),
        'note': note,
        'mood': mood,
      };
}

class PersonalLibrary {
  const PersonalLibrary({
    this.entries = const {},
    this.marks = const {},
    this.cues = const {},
    this.loaded = false,
  });
  final Map<String, JournalEntry> entries;
  final Map<String, Set<String>> marks;
  final Map<String, Map<int, String>> cues;
  final bool loaded;

  // Notes retain a snapshot when the underlying play ages out of statistics.
  List<JournalEntry> timeline(
    List<ListeningPlayEvent> plays, {
    String query = '',
    String mood = '',
    bool savedOnly = false,
  }) {
    final combined = Map.of(entries);
    for (final event in plays) {
      if (ListeningStatsState.isRadioEvent(event)) continue;
      final key = playKey(event);
      final saved = entries[key];
      combined[key] = saved == null
          ? JournalEntry(event)
          : JournalEntry(event, note: saved.note, mood: saved.mood);
    }
    final needle = query.trim().toLowerCase();
    return combined.values.where((entry) {
      if (savedOnly && !entry.saved || mood.isNotEmpty && mood != entry.mood) {
        return false;
      }
      final p = entry.play;
      return needle.isEmpty ||
          [
            p.title,
            p.artist,
            entry.note,
            entry.mood,
            ListeningStatsFormatter.dateKey(entry.date),
          ].any((s) => s.toLowerCase().contains(needle));
    }).toList()
      ..sort((a, b) => b.play.playedAtMs.compareTo(a.play.playedAtMs));
  }
}

/// Device-only, account-scoped data. Lyric bookmarks contain cue IDs only.
class PersonalLibraryController extends StateNotifier<PersonalLibrary> {
  PersonalLibraryController(String owner)
      : _key = '$prefix${owner.length}.${Uri.encodeComponent(owner)}.',
        super(const PersonalLibrary()) {
    ready = _load();
  }

  static const prefix = 'skift_personal_v1.';
  final String _key;
  late final Future<void> ready;
  late final SharedPreferences _prefs;
  static int _generation = 0;
  final _created = _generation;
  bool get _active => mounted && _created == _generation;

  Future<void> _load() async {
    _prefs = await SharedPreferences.getInstance();
    if (!_active) return;
    final entries = <String, JournalEntry>{};
    final marks = <String, Set<String>>{};
    final cues = <String, Map<int, String>>{};
    for (final key in _prefs.getKeys().where((k) => k.startsWith(_key))) {
      try {
        if (key.startsWith('${_key}play.')) {
          final data =
              jsonDecode(_prefs.getString(key)!) as Map<String, dynamic>;
          final play =
              ListeningPlayEvent.fromJson(data['play'] as Map<String, dynamic>);
          if (play.trackId.isEmpty || ListeningStatsState.isRadioEvent(play)) {
            continue;
          }
          entries[playKey(play)] = JournalEntry(
            play,
            note: data['note'] as String,
            mood: data['mood'] as String,
          );
        } else if (key.startsWith('${_key}cue.')) {
          final raw =
              jsonDecode(_prefs.getString(key)!) as Map<String, dynamic>;
          cues[key.substring(_key.length + 4)] = {
            for (final entry in raw.entries)
              if (entry.value is String && (int.tryParse(entry.key) ?? -1) >= 0)
                int.parse(entry.key): entry.value as String,
          };
        } else if (key.startsWith('${_key}lines.')) {
          marks[key.substring(_key.length + 6)] =
              _prefs.getStringList(key)!.toSet();
        }
      } catch (_) {
        // One invalid record must not hide the rest of the journal.
      }
    }
    state = PersonalLibrary(
      entries: entries,
      marks: marks,
      cues: cues,
      loaded: true,
    );
  }

  /// A null label removes the cue. Empty labels use automatic numbering.
  Future<void> setCue(String track, int ms, String? label) async {
    await ready;
    if (!_active || ms < 0) return;
    final key = '${_key}cue.$track';
    final next = <int, String>{...?state.cues[track]}..remove(ms);
    if (label != null) next[ms] = label.trim();
    final ok = next.isEmpty
        ? await _prefs.remove(key)
        : await _prefs.setString(
            key,
            jsonEncode({
              for (final item in next.entries) item.key.toString(): item.value,
            }),
          );
    if (!ok) throw StateError('Unable to update cues.');
    if (!_active) return;
    final cues = Map.of(state.cues)..remove(track);
    if (next.isNotEmpty) cues[track] = next;
    state = PersonalLibrary(
      entries: state.entries,
      marks: state.marks,
      cues: cues,
      loaded: true,
    );
  }

  Future<void> save(JournalEntry entry) async {
    await ready;
    if (!_active || ListeningStatsState.isRadioEvent(entry.play)) return;
    final id = playKey(entry.play);
    final key = '${_key}play.$id';
    final ok = entry.saved
        ? await _prefs.setString(key, jsonEncode(entry))
        : await _prefs.remove(key);
    if (!ok) throw StateError('Unable to update journal.');
    if (!_active) return;
    final entries = Map.of(state.entries)..remove(id);
    if (entry.saved) entries[id] = entry;
    state = PersonalLibrary(
      entries: entries,
      marks: state.marks,
      cues: state.cues,
      loaded: true,
    );
  }

  Future<void> toggleMark(String track, String cue) async {
    await ready;
    if (!_active) return;
    final key = '${_key}lines.$track';
    final next = {...?_prefs.getStringList(key)};
    if (!next.remove(cue)) next.add(cue);
    final ok = next.isEmpty
        ? await _prefs.remove(key)
        : await _prefs.setStringList(key, next.toList());
    if (!ok) throw StateError('Unable to update bookmarks.');
    if (!_active) return;
    final marks = Map.of(state.marks)..remove(track);
    if (next.isNotEmpty) marks[track] = next;
    state = PersonalLibrary(
      entries: state.entries,
      marks: marks,
      cues: state.cues,
      loaded: true,
    );
  }

  Future<void> clearJournal() async {
    await ready;
    if (!_active) return;
    for (final key
        in _prefs.getKeys().where((k) => k.startsWith('${_key}play.'))) {
      if (!_active) return;
      await _prefs.remove(key);
    }
    if (_active) {
      state =
          PersonalLibrary(marks: state.marks, cues: state.cues, loaded: true);
    }
  }

  static Future<void> clearAll(SharedPreferences prefs) async {
    _generation++;
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix))) {
      await prefs.remove(key);
    }
  }
}
