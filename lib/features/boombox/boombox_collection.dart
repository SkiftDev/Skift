import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/media_track.dart';

const tapeColors = [
  Color(0xffff8250),
  Color(0xff55d9ff),
  Color(0xff96dc62),
  Color(0xffff83ad),
  Color(0xffba9bff),
  Color(0xffb2f6d8),
];
const tapeStamps = ['★', '♥', '⚡', '✿'];
const tapeLengths = [60, 90, 120];

enum LightShow {
  bass('Bass'),
  rgb('RGB Ring'),
  spectrum('Spectrum'),
  neon('Neon Nights'),
  album('Album Glow'),
  blackout('Blackout');

  const LightShow(this.label);
  final String label;
}

class Mixtape {
  Mixtape({
    required this.name,
    required this.a,
    required this.b,
    this.minutes = 60,
    this.color = 0,
    this.stamp = 0,
    this.reverse = true,
    String? id,
  }) : id = id ?? DateTime.now().microsecondsSinceEpoch.toString();

  final String id, name;
  final int minutes, color, stamp;
  final bool reverse;
  final List<MediaTrack> a, b;

  int get capacity => minutes * 30;
  static int seconds(Iterable<MediaTrack> side) =>
      side.fold(0, (sum, t) => sum + t.durationSec);
  static bool accepts(MediaTrack t) =>
      !t.isLive &&
      t.provider != TrackProvider.radio &&
      t.id.isNotEmpty &&
      t.durationSec > 0;

  String? get problem {
    if (name.trim().isEmpty || name.characters.length > 36) {
      return 'Give your tape a name of up to 36 characters.';
    }
    if (a.isEmpty && b.isEmpty) return 'Add a song to either side.';
    if (!tapeLengths.contains(minutes) ||
        color < 0 ||
        color >= tapeColors.length ||
        stamp < 0 ||
        stamp >= tapeStamps.length) {
      return 'Unknown cassette format.';
    }
    final ids = <String>{};
    for (final side in [a, b]) {
      if (seconds(side) > capacity) {
        return 'Each side holds ${minutes ~/ 2} minutes. Choose a longer tape or remove a song.';
      }
      for (final t in side) {
        if (!accepts(t)) return 'Choose songs with a known duration.';
        if (!ids.add(t.id)) return 'A song can appear only once per tape.';
      }
    }
    return null;
  }

  List<MediaTrack> queue(bool sideB) => [
        ...sideB ? b : a,
        if (reverse) ...sideB ? a : b,
      ];

  Map<String, dynamic> _encode(Object Function(MediaTrack) encode) => {
        'name': name,
        'minutes': minutes,
        'color': color,
        'stamp': stamp,
        'reverse': reverse,
        'a': a.map(encode).toList(),
        'b': b.map(encode).toList(),
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        ..._encode(
          (t) => t.toJson()
            ..removeWhere(
              (k, v) =>
                  v == null ||
                  v == '' ||
                  (k == 'directStreamUrl' &&
                      t.provider != TrackProvider.server),
            ),
        ),
      };

  static Mixtape _decode(
    Map<String, dynamic> data,
    MediaTrack Function(Map<String, dynamic>) parse, {
    String? id,
  }) {
    List<MediaTrack> side(String key) =>
        (data[key] as List).cast<Map<String, dynamic>>().map(parse).toList();
    final tape = Mixtape(
      id: id,
      name: data['name'] as String,
      minutes: data['minutes'] as int,
      color: data['color'] as int,
      stamp: data['stamp'] as int,
      reverse: data['reverse'] as bool,
      a: side('a'),
      b: side('b'),
    );
    if (tape.problem != null) throw FormatException(tape.problem!);
    return tape;
  }

  static Mixtape fromJson(Map<String, dynamic> data) => _decode(
        data,
        (t) => MediaTrack.tryFromJson(t)!,
        id: data['id'] as String,
      );

  // Only send track metadata and public catalog IDs. Never accept a path,
  // stream URL, artwork URL or source ID from another device.
  static const linkPrefix = 'skift://tape/v1/';
  String get link {
    final data = _encode(
      (t) => {
        't': t.title,
        'a': t.artist,
        's': t.durationSec,
        if (t.provider == TrackProvider.ytmusic && t.videoId != null)
          'yt': t.videoId,
        if (t.provider == TrackProvider.soundcloud && t.scId != null)
          'sc': t.scId,
      },
    );
    return linkPrefix + base64Url.encode(utf8.encode(jsonEncode(data)));
  }

  static Mixtape importLink(String link, Iterable<MediaTrack> library) {
    const invalid = FormatException('Paste a valid Skift tape link.');
    if (!link.startsWith(linkPrefix) || link.length > 256000) throw invalid;
    try {
      final data = jsonDecode(
        utf8.decode(base64Url.decode(link.substring(linkPrefix.length))),
      ) as Map<String, dynamic>;
      return _decode(data, (item) {
        final title = item['t'] as String, artist = item['a'] as String;
        final sec = item['s'] as int;
        final video = item['yt'], sc = item['sc'];
        if (title.trim().isEmpty || sec < 1 || sec > 3600) throw invalid;
        if (video is String && RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(video)) {
          return MediaTrack(
            id: 'ytm_$video',
            provider: TrackProvider.ytmusic,
            title: title,
            artist: artist,
            videoId: video,
            durationSec: sec,
          );
        }
        if (sc is int && sc > 0) {
          return MediaTrack(
            id: 'soundcloud:$sc',
            provider: TrackProvider.soundcloud,
            title: title,
            artist: artist,
            scId: sc,
            durationSec: sec,
          );
        }
        return library.firstWhere(
          (t) =>
              accepts(t) &&
              t.title == title &&
              t.artist == artist &&
              t.durationSec == sec,
          orElse: () => throw FormatException(
            '“$title” is missing. Add it to your library before importing this tape.',
          ),
        );
      });
    } on FormatException catch (e) {
      if (e.message.startsWith('“')) rethrow;
      throw invalid;
    } catch (_) {
      throw invalid;
    }
  }
}

class DeckLook {
  const DeckLook({
    this.finish = 0,
    this.rings = 0,
    this.grille = 0,
    this.meter = 0,
    this.door = 0,
  });
  final int finish, rings, grille, meter, door;
  static const finishes = ['Champagne', 'Steel', 'Graphite', 'Rose'];
  static const tints = [
    null,
    Color(0xff8599a9),
    Color(0xff342d3b),
    Color(0xffb85a67),
  ];
  static const grilles = ['Mesh', 'Open', 'Bars'];
  static const meters = ['Spectrum', 'Stereo', 'VU'];
  static const doors = ['Classic', 'Smoke', 'Clear'];
  DeckLook copyWith({
    int? finish,
    int? rings,
    int? grille,
    int? meter,
    int? door,
  }) =>
      DeckLook(
        finish: finish ?? this.finish,
        rings: rings ?? this.rings,
        grille: grille ?? this.grille,
        meter: meter ?? this.meter,
        door: door ?? this.door,
      );
  List<int> toJson() => [finish, rings, grille, meter, door];
  factory DeckLook.decode(List<dynamic> data) {
    int index(int i, int count) {
      final item = i < data.length ? data[i] : null;
      return item is int && item >= 0 && item < count ? item : 0;
    }

    return DeckLook(
      finish: index(0, finishes.length),
      rings: index(1, tapeColors.length),
      grille: index(2, grilles.length),
      meter: index(3, meters.length),
      door: index(4, doors.length),
    );
  }
}

class BoomBoxBatteries {
  const BoomBoxBatteries({this.left = true, this.right = true});
  final bool left, right;
  bool get powered => left && right;
  int get count => (left ? 1 : 0) + (right ? 1 : 0);

  BoomBoxBatteries toggle(int slot) => slot == 0
      ? BoomBoxBatteries(left: !left, right: right)
      : BoomBoxBatteries(left: left, right: !right);
}

class BoomBoxCollection {
  BoomBoxCollection(this._prefs, String owner)
      : _key = 'skift_boombox_v1.$owner' {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    for (final row in data['tapes'] as List) {
      tapes.add(Mixtape.fromJson(row as Map<String, dynamic>));
    }
    for (final (i, row) in (data['looks'] as List).take(looks.length).indexed) {
      looks[i] = DeckLook.decode(row as List);
    }
    slot = (data['slot'] as int).clamp(0, looks.length - 1);
    bassExplosion = data['bassExplosion'] == true;
    softImpact = data['softImpact'] == true;
    batteries = BoomBoxBatteries(
      left: data['batteryLeft'] != false,
      right: data['batteryRight'] != false,
    );
    lightShow = LightShow.values
            .where((m) => m.name == data['lightShow'])
            .firstOrNull ??
        LightShow.bass;
    awakeCharging = data['awakeCharging'] == true;
    clock12h = data['clock12h'] == true;
  }

  final SharedPreferences _prefs;
  final String _key;
  final tapes = <Mixtape>[];
  final looks = [
    const DeckLook(),
    const DeckLook(finish: 1, rings: 1, grille: 2, meter: 1, door: 1),
    const DeckLook(finish: 2, rings: 4, grille: 1, meter: 2, door: 2),
  ];
  int slot = 0;
  bool bassExplosion = false, softImpact = false;
  BoomBoxBatteries batteries = const BoomBoxBatteries();
  LightShow lightShow = LightShow.bass;
  bool awakeCharging = false, clock12h = false;
  DeckLook get look => looks[slot];
  Future<bool> save() => _prefs.setString(
        _key,
        jsonEncode({
          'tapes': tapes,
          'looks': looks,
          'slot': slot,
          'bassExplosion': bassExplosion,
          'softImpact': softImpact,
          'batteryLeft': batteries.left,
          'batteryRight': batteries.right,
          'lightShow': lightShow.name,
          'awakeCharging': awakeCharging,
          'clock12h': clock12h,
        }),
      );
}
