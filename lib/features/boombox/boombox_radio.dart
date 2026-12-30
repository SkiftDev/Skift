import '../../core/models/media_track.dart';
import '../../core/network/direct_ytmusic_client.dart';

// Metadata snapshot from the three YouTube Music song radios. The first
// three release IDs are also the seeds for fresh results on the device.
const _snapshot = [
  (
    '3aZx9TMV6Qk',
    'Rave Call (HELLO B!TCH)',
    'BEAUZ, Chris El Greco, CERES',
    120
  ),
  (
    'I9CP4Z0c4w8',
    'Axel F (Take It To The Floor)',
    'W&W, VINAI, Gabry Ponte',
    140
  ),
  (
    'DxWk6_l2NVg',
    'Thank You (Not So Bad)',
    'W&W, Dimitri Vegas & Like Mike, Tiësto, Dido',
    140
  ),
  ('It8jPCwljyY', 'I Like It Bad', 'BEAUZ, Ceres', 159),
  (
    'TgHB5BvtFvc',
    'Danza Kuduro (feat. Lucenzo & Don Omar)',
    'W&W, AXMO, André Schnura',
    170
  ),
  ('srCDSB4yqxw', 'So Jump', 'Chris El Greco', 147),
  (
    'JjzAQzgjnMI',
    'Mockingbird',
    'Tiësto, Dimitri Vegas & Like Mike, Gabry Ponte',
    155
  ),
  (
    '-LO1PUGhaqg',
    'Feel Love',
    'Dimitri Vegas, Like Mike, Maddix, The Rocketman',
    171
  ),
  ('C6V_NyTF3Q0', 'Rave Therapy', 'Maddix, Bassjackers', 158),
  ('PxIpA4azf_4', 'Frontier (Extended Mix)', 'VINAI, SCNDL', 207),
  ('266PdkxYmc4', 'Push Up', 'Olympix', 124),
  ('igmXoh2dHhc', 'Tokyo Drift', 'Blasterjaxx, Vion Konger', 147),
  ('paaf1lhQF3I', 'Heaven', 'Rackwheel', 128),
  ('KDyDPSBzzVo', 'Come On Baddie Let\'s Go Party', 'BEAUZ, NOYSE', 154),
  ('uRFfPNo1C3Q', 'Heaven Is A Place On Earth', 'W&W, AXMO', 165),
  ('hmdR9lacEkI', 'LET\'S GET FKD UP', 'Alok, Mondello\'G, CERES, Tribbs', 122),
  ('zSEaTRUEfjw', 'Tarantella', 'Gabry Ponte, KEL', 146),
  ('eop_38SSg0g', 'Freak in me', 'FOVOS, Loosie Grind', 158),
  ('VWOzbZofbog', 'TiK ToK', 'VINAI, JKRS, MetaBoy', 124),
  ('gfdyoNh6DMo', 'Riverside', 'MARE, NALYRO, Lawstylez, Mike Gudmann', 120),
  ('QiBU60Q8bfU', 'The Final Countdown', 'Sunlike Brothers, Bisken, LVNA', 175),
  ('lgPKwovtScw', 'Don\'t Stop The Music (Extended Mix)', 'Bisken', 185),
  ('v1J9W5UW62M', 'There\'s No Goin\' Back', 'BEAUZ, triangel', 152),
  ('tGel_oZFVmA', 'God Is A Girl', 'W&W, Groove Coverage', 195),
  ('yRtEy4IbnyA', '303', 'CERES, ILYAA', 132),
  (
    'qRyx5YgqR54',
    'He\'s A Pirate (Save Me)',
    'Gabry Ponte, Steve Aoki, KEL',
    154
  ),
  ('kCUCDwzc7zk', 'Dirty Rave', 'Ben Nicky, Restricted', 151),
  ('i2KkBd3PDvc', 'Bounce Generation', 'TJR, VINAI', 229),
  ('hssSTXMcyBQ', 'ЗАВОД', 'ZAPRAVKA', 123),
  ('4Kv6HY0dj7Q', 'Rock That Body', 'Zusebi', 120),
  ('5g6V40_fNU0', 'In the End', 'Tiscore', 132),
  ('MwgzyS3kjfI', 'Ocho (BEAUZ & KEVU VIP) [Radio Edit]', 'BEAUZ, Kevu', 117),
  ('gqm_ynUt2L0', 'Dragostea Din Tei (W&W Remix)', 'O-Zone, W&W', 175),
  ('40b6-L40ALc', 'NO BATIDÃO (W&W REMIX)', 'ZXKAI, slxughter, W&W', 157),
  ('ypLoV4M36LI', 'Lights and Acid', 'Marie Vaunt, AREA ØNE, CERES', 151),
  (
    'OFvMh9URYw0',
    'Thunder (Extended Mix)',
    'Gabry Ponte, LUM!X, Prezioso',
    217
  ),
  (
    'Dd3u7Km7p4s',
    'Around the World (La La La La La)',
    'Hitak, TECHNO KING',
    127
  ),
  ('un2cdBA1ma4', 'FULL POWER', 'Creeds, Gonzi', 160),
  ('K9AM9XqYn-Y', 'I Was Made', 'VINAI, Le Pedre', 156),
  (
    'B5zjYZBShJ8',
    'Ray Of Solar (Tiësto Remix)',
    'Swedish House Mafia, Tiësto',
    216
  ),
  ('hId5vgvffXY', 'BASS DOWN LOW', 'Lupage', 167),
  ('yq66T_QTJKE', 'ON THE FLOOR HARDTEKK', 'Conqr', 88),
  ('yYm9eyUhnTs', 'Seven Nation Army', 'Tungevaag, KRAIZ', 158),
  ('6o-M63I654Q', 'FEFE', 'BEAUZ, The Infamous', 151),
  ('LGwKN5G9EK4', 'YEAH', 'Dimitri Vegas & Like Mike, W&W, Marnik', 142),
  ('dIiPM7Iyvlk', 'AYO (feat. Ceres)', 'VINNE, NOTOKAY', 200),
  (
    'uDPptpD9APs',
    'Not Alone (feat. Diana Goldberg)',
    'Gabry Ponte, Naeleck',
    166
  ),
  ('l8R8uwPlAFo', 'L\'Amour Toujours', 'Robert Falcon, Wasback', 136),
  ('f-ng3RMy8fU', 'Fake Doctor', 'Majes', 135),
  (
    'bopWEN0v9Y8',
    'Turn The Tide (feat. Sylver)',
    'Dimitri Vegas, Sylver, Pat B',
    136
  ),
  ('3JCTPkW17zU', 'Sucker', 'Nicolas Julian', 124),
  ('hl0AtMD9TAQ', 'Better Off Alone', 'Josh Le Tissier', 195),
  ('ihQzN0753Hg', 'Bel Mercy', 'BEAUZ', 113),
  ('2ao6q7RB46k', 'Ritmo De La Noche (Vamos A La Playa)', 'W&W, AXMO', 172),
  ('vkT-mvhqaqQ', 'Lethal Industry (Rose Ringed Remix)', 'Tiësto', 183),
  ('xMP2Hi6uVeY', 'SHOWER (CHRIS EL GRECO REMIX)', 'Chris El Greco', 138),
  ('TE0IfygCwEM', 'Superman (feat. Shibui)', 'VINAI, Paolo Pellegrino', 137),
  ('20MZ7h3ldJE', 'My Humps', 'BEAUZ, JKRS', 145),
  (
    'C2-nwwi53lU',
    'Take on Me (Main Stage)',
    'Felix Harrer, Rimini Rockaz',
    146
  ),
  (
    '501KQwvGOLY',
    'Like A G6 (with Naeleck) (feat. Naeleck)',
    'Timmy Trumpet, Poltergst',
    149
  ),
];

final _catalog = [
  for (final (id, title, artist, seconds) in _snapshot)
    MediaTrack(
      id: 'ytm_$id',
      videoId: id,
      title: title,
      artist: artist,
      durationSec: seconds,
      provider: TrackProvider.ytmusic,
      artworkUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
      accentSeed: id.codeUnits.fold<int>(0, (sum, unit) => sum + unit),
    ),
];

final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final _edition = RegExp(r'[\[(]');

String _key(String value) => value
    .toLowerCase()
    .replaceAll('ë', 'e')
    .replaceAll('!', 'i')
    .replaceAll(_nonWord, '');
String _title(String title) => _key(title.split(_edition).first);

class BoomBoxRadio {
  static const size = 60;
  static final seeds = _catalog.take(3).toList(growable: false);

  static Future<List<MediaTrack>> load(
    DirectYtMusicClient client, {
    bool refresh = false,
  }) async {
    final pages = await Future.wait(seeds.map((seed) async {
      try {
        return await client
            .fetchRadioTracks(
              seed.videoId!,
              limit: size,
              forceRefresh: refresh,
            )
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        // One unavailable radio must not discard the other stations.
        return const <MediaTrack>[];
      }
    }));
    return mix(pages);
  }

  // Keep each radio's ranking while giving all three seeds equal turns.
  static List<MediaTrack> mix(List<List<MediaTrack>> pages) {
    final ids = <String>{};
    final titles = <String>{};
    final tracks = <MediaTrack>[];
    void add(MediaTrack song) {
      final id = song.videoId ?? '';
      final key = _title(song.title);
      if (tracks.length >= size ||
          !DirectYtMusicClient.isValidVideoId(id) ||
          song.isLive ||
          song.artist.trim().isEmpty ||
          song.durationSec < 60 ||
          song.durationSec > 480 ||
          key.isEmpty ||
          !ids.add(id) ||
          !titles.add(key)) {
        return;
      }
      tracks.add(song);
    }

    seeds.forEach(add);
    for (var i = 0; i < size && tracks.length < size; i++) {
      for (final page in pages) {
        if (i < page.length) add(page[i]);
      }
    }
    _catalog.forEach(add);
    return tracks;
  }

  static Map<String, MediaTrack> savedCopies(
    List<MediaTrack> songs,
    Iterable<MediaTrack> library,
  ) {
    final byTitle = {for (final song in songs) _title(song.title): song};
    final byVideo = {for (final song in songs) song.videoId!: song};
    final saved = <String, MediaTrack>{};
    for (final file in library) {
      if (!file.isLocal || file.isLive) continue;
      final exact = byVideo[file.videoId];
      if (exact != null) {
        saved[exact.id] = file;
        continue;
      }
      final song = byTitle[_title(file.title)];
      if (song == null || saved.containsKey(song.id)) continue;
      final artist = _key(file.artist);
      final match = song.artist.split(', ').any((name) {
        final credit = _key(name);
        return credit.isNotEmpty && artist.contains(credit);
      });
      if (match &&
          (_key(file.title) == _key(song.title) ||
              _key(file.title) == _title(song.title))) {
        saved[song.id] = file;
      }
    }
    return saved;
  }
}
