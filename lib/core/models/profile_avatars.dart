import 'package:material_ui/material_ui.dart';

/// Metadata for a bundled illustrated Skift character profile avatar.
class SkiftProfileAvatar {
  const SkiftProfileAvatar({
    required this.id,
    required this.name,
    required this.tagline,
    required this.assetPath,
    required this.backdropColor,
  });

  final String id;
  final String name;
  final String tagline;
  final String assetPath;
  final Color backdropColor;

  /// Canonical URI stored in `SkiftUser.avatarUrl` and synced across devices.
  String get uri => '${SkiftProfileAvatars.uriScheme}$id';
}

/// Registry of the 10 bundled illustrated Skift profile characters.
class SkiftProfileAvatars {
  const SkiftProfileAvatars._();

  static const String uriScheme = 'larrbi-avatar://';
  static const String localFileUriScheme = 'larrbi-local-avatar://';

  static const List<SkiftProfileAvatar> catalog = <SkiftProfileAvatar>[
    SkiftProfileAvatar(
      id: '01_boogie_bot',
      name: 'Boogie Bot',
      tagline: 'Beat-synced synth buddy',
      assetPath: 'assets/avatars/avatar_01_boogie_bot.webp',
      backdropColor: Color(0xFFFF9DBB),
    ),
    SkiftProfileAvatar(
      id: '02_disco_blob',
      name: 'Disco Blob',
      tagline: 'Pure chorus energy',
      assetPath: 'assets/avatars/avatar_02_disco_blob.webp',
      backdropColor: Color(0xFF6CE7CC),
    ),
    SkiftProfileAvatar(
      id: '03_bassy_cyclops',
      name: 'Bassy',
      tagline: 'Sub-bass connoisseur',
      assetPath: 'assets/avatars/avatar_03_bassy_cyclops.webp',
      backdropColor: Color(0xFFFFE27C),
    ),
    SkiftProfileAvatar(
      id: '04_vibe_bean',
      name: 'Vibe Bean',
      tagline: 'Too cool for skip',
      assetPath: 'assets/avatars/avatar_04_vibe_bean.webp',
      backdropColor: Color(0xFFFFB485),
    ),
    SkiftProfileAvatar(
      id: '05_petal_pop',
      name: 'Petal Pop',
      tagline: 'Sunny indie daydreamer',
      assetPath: 'assets/avatars/avatar_05_petal_pop.webp',
      backdropColor: Color(0xFF67BFFF),
    ),
    SkiftProfileAvatar(
      id: '06_tri_jam',
      name: 'Tri-Jam',
      tagline: 'Triple-tempo hype',
      assetPath: 'assets/avatars/avatar_06_tri_jam.webp',
      backdropColor: Color(0xFF57E3DB),
    ),
    SkiftProfileAvatar(
      id: '07_fuzz_dj',
      name: 'Fuzz DJ',
      tagline: 'Late-night crate digger',
      assetPath: 'assets/avatars/avatar_07_fuzz_dj.webp',
      backdropColor: Color(0xFFFFDD69),
    ),
    SkiftProfileAvatar(
      id: '08_mellow_cube',
      name: 'Mellow Cube',
      tagline: 'Lo-fi chill companion',
      assetPath: 'assets/avatars/avatar_08_mellow_cube.webp',
      backdropColor: Color(0xFFC9A6FF),
    ),
    SkiftProfileAvatar(
      id: '09_crumb_beat',
      name: 'Crumb Beat',
      tagline: 'Crunchy analog groove',
      assetPath: 'assets/avatars/avatar_09_crumb_beat.webp',
      backdropColor: Color(0xFF98AFFF),
    ),
    SkiftProfileAvatar(
      id: '10_rainbow_boop',
      name: 'Rainbow Boop',
      tagline: 'Every genre, zero skips',
      assetPath: 'assets/avatars/avatar_10_rainbow_boop.webp',
      backdropColor: Color(0xFFFF9ED1),
    ),
  ];

  static bool isPresetUri(String? raw) {
    final trimmed = (raw ?? '').trim();
    return trimmed.startsWith(uriScheme);
  }

  static bool isLocalFileUri(String? raw) {
    final trimmed = (raw ?? '').trim();
    return trimmed.startsWith(localFileUriScheme) &&
        trimmed.length > localFileUriScheme.length;
  }

  static String localFileUriForPath(String path) =>
      '$localFileUriScheme${path.trim()}';

  static String? localFilePathForUri(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (!trimmed.startsWith(localFileUriScheme)) return null;
    final path = trimmed.substring(localFileUriScheme.length).trim();
    return path.isEmpty ? null : path;
  }

  static SkiftProfileAvatar? fromUri(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (!trimmed.startsWith(uriScheme)) return null;
    final id = trimmed.substring(uriScheme.length);
    for (final avatar in catalog) {
      if (avatar.id == id) return avatar;
    }
    return null;
  }

  static String? assetPathForUri(String? raw) => fromUri(raw)?.assetPath;
}
