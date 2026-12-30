import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LetterCase {
  original('Original'),
  lower('lowercase'),
  upper('UPPERCASE'),
  words('Title Case'),
  sentence('Sentence case');

  const LetterCase(this.label);
  final String label;

  static final _initial = RegExp(r'\p{L}', unicode: true);
  static final _word =
      RegExp(r"[\p{L}\p{M}\p{N}]+(?:['’][\p{L}\p{M}\p{N}]+)*", unicode: true);

  String apply(String input) {
    switch (this) {
      case original:
        return input;
      case upper:
        return input.toUpperCase();
      case lower:
        return input.toLowerCase();
      case words:
        return input.toLowerCase().replaceAllMapped(
            _word,
            (m) => m[0]!.replaceFirstMapped(
                _initial, (letter) => letter[0]!.toUpperCase()));
      case sentence:
        return input
            .toLowerCase()
            .replaceFirstMapped(_initial, (m) => m[0]!.toUpperCase());
    }
  }
}

enum LockDetails { full, text, hidden }

enum ThumbnailShape { original, square, soft, circle }

enum ListeningBackdrop { glow, black, sleeve }

enum LockAction {
  none('None'),
  favorite('Favorite'),
  shuffle('Shuffle'),
  repeat('Repeat'),
  rewind('Rewind'),
  forward('Fast-forward');

  const LockAction(this.label);
  final String label;
}

class MusicStyle {
  const MusicStyle({
    this.titles = LetterCase.original,
    this.artists = LetterCase.original,
    this.cleanTitles = false,
    this.thumbnails = ThumbnailShape.original,
    this.monochrome = false,
    this.lockDetails = LockDetails.full,
    this.firstAction = LockAction.none,
    this.secondAction = LockAction.none,
    this.glass = true,
    this.motion = false,
    this.lyrics = false,
    this.backdrop = ListeningBackdrop.glow,
    this.clock = true,
    this.remaining = false,
    this.startLocked = false,
  });

  final LetterCase titles, artists;
  final ThumbnailShape thumbnails;
  final LockDetails lockDetails;
  final ListeningBackdrop backdrop;
  final LockAction firstAction, secondAction;
  final bool glass, motion, lyrics;
  final bool cleanTitles, monochrome, clock, remaining, startLocked;

  static final _videoTag = RegExp(
    r'\s*[\[(]\s*(?:official\s+)?(?:(?:music|lyric|lyrics)\s+)?(?:video|audio|lyrics?|visuali[sz]er)\s*[\])]\s*$',
    caseSensitive: false,
  );

  String title(String raw) {
    if (!cleanTitles) return titles.apply(raw);
    final clean = raw.replaceFirst(_videoTag, '').trim();
    return titles.apply(clean.isEmpty ? raw : clean);
  }

  String artist(String raw) => artists.apply(raw);

  // Keep changes to the listening view independent of the system media queue.
  (
    LetterCase,
    LetterCase,
    bool,
    LockDetails,
    LockAction,
    LockAction
  ) get mediaSignature =>
      (titles, artists, cleanTitles, lockDetails, firstAction, secondAction);
  (LetterCase, LetterCase, bool) get labelSignature =>
      (titles, artists, cleanTitles);

  MusicStyle copyWith({
    LetterCase? titles,
    LetterCase? artists,
    bool? cleanTitles,
    ThumbnailShape? thumbnails,
    bool? monochrome,
    LockDetails? lockDetails,
    LockAction? firstAction,
    LockAction? secondAction,
    bool? glass,
    bool? motion,
    bool? lyrics,
    ListeningBackdrop? backdrop,
    bool? clock,
    bool? remaining,
    bool? startLocked,
  }) =>
      MusicStyle(
        titles: titles ?? this.titles,
        artists: artists ?? this.artists,
        cleanTitles: cleanTitles ?? this.cleanTitles,
        thumbnails: thumbnails ?? this.thumbnails,
        monochrome: monochrome ?? this.monochrome,
        lockDetails: lockDetails ?? this.lockDetails,
        firstAction: firstAction ?? this.firstAction,
        secondAction: secondAction ?? this.secondAction,
        glass: glass ?? this.glass,
        motion: motion ?? this.motion,
        lyrics: lyrics ?? this.lyrics,
        backdrop: backdrop ?? this.backdrop,
        clock: clock ?? this.clock,
        remaining: remaining ?? this.remaining,
        startLocked: startLocked ?? this.startLocked,
      );

  Map<String, Object> toJson() => {
        'titles': titles.name,
        'artists': artists.name,
        'cleanTitles': cleanTitles,
        'thumbnails': thumbnails.name,
        'monochrome': monochrome,
        'lockDetails': lockDetails.name,
        'firstAction': firstAction.name,
        'secondAction': secondAction.name,
        'glass': glass,
        'motion': motion,
        'lyrics': lyrics,
        'backdrop': backdrop.name,
        'clock': clock,
        'remaining': remaining,
        'startLocked': startLocked,
      };

  factory MusicStyle.fromJson(Map<String, dynamic> data) {
    T read<T extends Enum>(List<T> values, String key) =>
        values.where((e) => e.name == data[key]).firstOrNull ?? values.first;
    return MusicStyle(
      titles: read(LetterCase.values, 'titles'),
      artists: read(LetterCase.values, 'artists'),
      cleanTitles: data['cleanTitles'] == true,
      thumbnails: read(ThumbnailShape.values, 'thumbnails'),
      monochrome: data['monochrome'] == true,
      lockDetails: read(LockDetails.values, 'lockDetails'),
      firstAction: data['seekButtons'] == true
          ? LockAction.rewind
          : read(LockAction.values, 'firstAction'),
      secondAction: data['seekButtons'] == true
          ? LockAction.forward
          : read(LockAction.values, 'secondAction'),
      glass: data['glass'] != false,
      motion: data['motion'] == true,
      lyrics: data['lyrics'] == true,
      backdrop: read(ListeningBackdrop.values, 'backdrop'),
      clock: data['clock'] != false,
      remaining: data['remaining'] == true,
      startLocked: data['startLocked'] == true,
    );
  }
}

final musicStyleProvider =
    StateNotifierProvider<MusicStyleController, MusicStyle>(
  (ref) => MusicStyleController(const MusicStyle()),
);

class MusicStyleController extends StateNotifier<MusicStyle> {
  MusicStyleController(super.state);
  static const key = 'skift_music_style_v1';

  static Future<MusicStyle> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return MusicStyle.fromJson(
          jsonDecode(prefs.getString(key) ?? '{}') as Map<String, dynamic>);
    } catch (_) {
      return const MusicStyle();
    }
  }

  Future<bool> save(MusicStyle next) async {
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(key, jsonEncode(next));
    } catch (_) {
      return false;
    }
  }
}

// Inherited access also covers non-Riverpod rows, routes and overlays.
class MusicStyleScope extends InheritedWidget {
  const MusicStyleScope({super.key, required this.style, required super.child});
  final MusicStyle style;
  @override
  bool updateShouldNotify(MusicStyleScope oldWidget) =>
      style.labelSignature != oldWidget.style.labelSignature ||
      style.thumbnails != oldWidget.style.thumbnails ||
      style.monochrome != oldWidget.style.monochrome;
}

extension MusicLabels on BuildContext {
  MusicStyle get musicStyle =>
      dependOnInheritedWidgetOfExactType<MusicStyleScope>()?.style ??
      const MusicStyle();
  String musicTitle(String raw) => musicStyle.title(raw);
  String musicArtist(String raw) => musicStyle.artist(raw);
}
