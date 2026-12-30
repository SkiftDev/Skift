import 'artwork_url_resolver.dart';

/// Supported track origins matching Skift Web backend providers + on-device local vault.
enum TrackProvider {
  ytmusic,
  soundcloud,
  server,
  radio,
  local;

  String get badgeLabel {
    switch (this) {
      case TrackProvider.ytmusic:
        return 'YTM';
      case TrackProvider.soundcloud:
        return 'SC';
      case TrackProvider.server:
        return 'CRATE';
      case TrackProvider.radio:
        return 'LIVE';
      case TrackProvider.local:
        return 'LOCAL';
    }
  }
}

/// Unified audio track model mapped to Skift Web JSON payloads:
/// - YouTube Music (`includes/ytmusic_bridge.php`: `id`, `videoId`, `title`, `artist`, `album`, `durationSec`, `artwork`, `proxyUrl`)
/// - SoundCloud (`includes/soundcloud_bridge.php`: `scId`, `title`, `artist`, `artwork`, `duration`, `proxyUrl`)
/// - Server/R2 Library (`includes/db.php::format_track_row`: `id`, `dbId`, `name`, `artist`, `duration`, `url`, `stemStatus`)
class MediaTrack {
  const MediaTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.provider,
    this.album = '',
    this.artistBrowseId = '',
    this.videoId,
    this.scId,
    this.serverDbId,
    this.durationSec = 0,
    this.artworkUrl = '',
    this.localFilePath = '',
    this.localCoverPath = '',
    this.relativeStreamPath = '',
    this.directStreamUrl = '',
    this.isFavorite = false,
    this.isLive = false,
    this.isLosslessAvailable = false,
    this.stemStatus = 'none',
    this.accentSeed = 0,
    this.cueStartMs,
    this.cueEndMs,
    this.cueTrackNumber,
    this.cueSheetPath = '',
  });

  final String id;
  final String title;
  final String artist;
  final TrackProvider provider;
  final String album;
  final String artistBrowseId;
  final String? videoId;
  final int? scId;
  final int? serverDbId;
  final int durationSec;
  final String artworkUrl;
  final String localFilePath;
  final String localCoverPath;
  final String relativeStreamPath;
  final String directStreamUrl;
  final bool isFavorite;
  final bool isLive;
  final bool isLosslessAvailable;
  final String stemStatus;
  final int accentSeed;
  final int? cueStartMs;
  final int? cueEndMs;
  final int? cueTrackNumber;
  final String cueSheetPath;

  bool get isCueTrack => cueStartMs != null;

  bool get isLocal =>
      provider == TrackProvider.local && localFilePath.isNotEmpty;

  /// True for any track originating from the device's local library, including
  /// history entries reconstructed without a [localFilePath].
  bool get isLocalOrigin =>
      provider == TrackProvider.local || localFilePath.isNotEmpty;

  /// Effective artwork reference: prefers a privately cached local cover file
  /// when present, otherwise returns the remote artwork URL.
  String get effectiveArtwork =>
      localCoverPath.isNotEmpty ? localCoverPath : artworkUrl;

  String get formattedDuration {
    if (isLive) return 'LIVE';
    if (durationSec <= 0) return '--:--';
    final minutes = durationSec ~/ 60;
    final seconds = durationSec % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// Resolves an absolute playback URL against the configured Skift Web base URL.
  String resolvePlaybackUrl(
    String baseUrl, {
    String quality = 'auto',
  }) {
    if (directStreamUrl.startsWith('http://') ||
        directStreamUrl.startsWith('https://')) {
      return directStreamUrl;
    }

    if (provider == TrackProvider.ytmusic &&
        videoId != null &&
        videoId!.isNotEmpty) {
      final q = Uri.encodeQueryComponent(quality);
      final v = Uri.encodeQueryComponent(videoId!);
      final t = Uri.encodeQueryComponent(title);
      final a = Uri.encodeQueryComponent(artist);
      return '$baseUrl/api.php?action=yt_stream&v=$v&quality=$q&title=$t&artist=$a&dur=$durationSec';
    }

    if (provider == TrackProvider.soundcloud && scId != null && scId! > 0) {
      return '$baseUrl/api.php?action=sc_stream&id=$scId';
    }

    if (relativeStreamPath.isNotEmpty) {
      if (relativeStreamPath.startsWith('http://') ||
          relativeStreamPath.startsWith('https://')) {
        return relativeStreamPath;
      }
      final cleaned = relativeStreamPath.startsWith('/')
          ? relativeStreamPath.substring(1)
          : relativeStreamPath;
      return '$baseUrl/$cleaned';
    }

    if (serverDbId != null && serverDbId! > 0) {
      return '$baseUrl/api.php?action=stream&id=$serverDbId';
    }

    return '';
  }

  MediaTrack copyWith({
    String? title,
    String? artist,
    String? album,
    String? artistBrowseId,
    int? durationSec,
    String? artworkUrl,
    String? localFilePath,
    String? localCoverPath,
    bool? isFavorite,
    String? stemStatus,
  }) {
    return MediaTrack(
      id: id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      provider: provider,
      album: album ?? this.album,
      artistBrowseId: artistBrowseId ?? this.artistBrowseId,
      videoId: videoId,
      scId: scId,
      serverDbId: serverDbId,
      durationSec: durationSec ?? this.durationSec,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      localFilePath: localFilePath ?? this.localFilePath,
      localCoverPath: localCoverPath ?? this.localCoverPath,
      relativeStreamPath: relativeStreamPath,
      directStreamUrl: directStreamUrl,
      isFavorite: isFavorite ?? this.isFavorite,
      isLive: isLive,
      isLosslessAvailable: isLosslessAvailable,
      stemStatus: stemStatus ?? this.stemStatus,
      accentSeed: accentSeed,
      cueStartMs: cueStartMs,
      cueEndMs: cueEndMs,
      cueTrackNumber: cueTrackNumber,
      cueSheetPath: cueSheetPath,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'artist': artist,
      'provider': provider.name,
      'album': album,
      if (artistBrowseId.isNotEmpty) 'artistBrowseId': artistBrowseId,
      'videoId': videoId,
      'scId': scId,
      'serverDbId': serverDbId,
      'durationSec': durationSec,
      'artworkUrl': artworkUrl,
      'localFilePath': localFilePath,
      'localCoverPath': localCoverPath,
      'relativeStreamPath': relativeStreamPath,
      'directStreamUrl': directStreamUrl,
      'isFavorite': isFavorite,
      'isLive': isLive,
      'isLosslessAvailable': isLosslessAvailable,
      'stemStatus': stemStatus,
      'accentSeed': accentSeed,
      if (cueStartMs != null) 'cueStartMs': cueStartMs,
      if (cueEndMs != null) 'cueEndMs': cueEndMs,
      if (cueTrackNumber != null) 'cueTrackNumber': cueTrackNumber,
      if (cueSheetPath.isNotEmpty) 'cueSheetPath': cueSheetPath,
    };
  }

  static MediaTrack? tryFromJson(Map<String, dynamic> json) {
    final id = _str(json['id']);
    final title = _str(json['title']);
    if (id.isEmpty || title.isEmpty) return null;
    final rawProvider = _str(json['provider']);
    final provider = TrackProvider.values.firstWhere(
      (p) => p.name == rawProvider,
      orElse: () => TrackProvider.ytmusic,
    );
    final rawVid = _str(json['videoId']);
    final scId = _int(json['scId']);
    final serverDbId = _int(json['serverDbId']);
    final seed = _int(json['accentSeed']);
    return MediaTrack(
      id: id,
      title: title,
      artist: _str(json['artist'], fallback: 'Unknown Artist'),
      provider: provider,
      album: _str(json['album']),
      artistBrowseId: _str(json['artistBrowseId']),
      videoId: rawVid.isNotEmpty ? rawVid : null,
      scId: scId > 0 ? scId : null,
      serverDbId: serverDbId > 0 ? serverDbId : null,
      durationSec: _int(json['durationSec']),
      artworkUrl: _str(json['artworkUrl']),
      localFilePath: _str(json['localFilePath']),
      localCoverPath: _str(json['localCoverPath']),
      relativeStreamPath: _str(json['relativeStreamPath']),
      directStreamUrl: _str(json['directStreamUrl']),
      isFavorite: json['isFavorite'] == true,
      isLive: json['isLive'] == true,
      isLosslessAvailable: json['isLosslessAvailable'] == true,
      stemStatus: _str(json['stemStatus'], fallback: 'none'),
      accentSeed: seed != 0 ? seed : id.hashCode,
      cueStartMs: json['cueStartMs'] != null ? _int(json['cueStartMs']) : null,
      cueEndMs: json['cueEndMs'] != null ? _int(json['cueEndMs']) : null,
      cueTrackNumber:
          json['cueTrackNumber'] != null ? _int(json['cueTrackNumber']) : null,
      cueSheetPath: _str(json['cueSheetPath']),
    );
  }

  Map<String, dynamic> toLocalJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'durationSec': durationSec,
      'artworkUrl': artworkUrl,
      'localFilePath': localFilePath,
      'localCoverPath': localCoverPath,
      'isLosslessAvailable': isLosslessAvailable,
      'accentSeed': accentSeed,
      if (cueStartMs != null) 'cueStartMs': cueStartMs,
      if (cueEndMs != null) 'cueEndMs': cueEndMs,
      if (cueTrackNumber != null) 'cueTrackNumber': cueTrackNumber,
      if (cueSheetPath.isNotEmpty) 'cueSheetPath': cueSheetPath,
    };
  }

  factory MediaTrack.fromLocalJson(Map<String, dynamic> json) {
    final path = _str(json['localFilePath']);
    final id = _str(json['id']).isNotEmpty ? _str(json['id']) : 'local_${path.hashCode}';
    return MediaTrack(
      id: id,
      title: _str(json['title'], fallback: 'Unknown Track'),
      artist: _str(json['artist'], fallback: 'Unknown Artist'),
      album: _str(json['album']),
      provider: TrackProvider.local,
      durationSec: _int(json['durationSec']),
      artworkUrl: _str(json['artworkUrl']),
      localFilePath: path,
      localCoverPath: _str(json['localCoverPath']),
      isLosslessAvailable: json['isLosslessAvailable'] == true,
      accentSeed: _int(json['accentSeed']) != 0 ? _int(json['accentSeed']) : id.hashCode,
      cueStartMs: json['cueStartMs'] != null ? _int(json['cueStartMs']) : null,
      cueEndMs: json['cueEndMs'] != null ? _int(json['cueEndMs']) : null,
      cueTrackNumber:
          json['cueTrackNumber'] != null ? _int(json['cueTrackNumber']) : null,
      cueSheetPath: _str(json['cueSheetPath']),
    );
  }

  factory MediaTrack.fromYtmJson(Map<String, dynamic> json) {
    final vid = _str(json['videoId']).isNotEmpty
        ? _str(json['videoId'])
        : _str(json['providerId']);
    final id = _str(json['id']).isNotEmpty ? _str(json['id']) : 'ytm_$vid';
    final title = _str(json['title']).isNotEmpty
        ? _str(json['title'])
        : _str(json['name'], fallback: 'Untitled');
    final artist = _str(json['artist'], fallback: 'YouTube Music');
    return MediaTrack(
      id: id,
      title: title,
      artist: artist,
      album: _str(json['album']),
      artistBrowseId: _str(json['artistBrowseId']),
      provider: TrackProvider.ytmusic,
      videoId: vid.isNotEmpty ? vid : null,
      durationSec: _int(json['durationSec'] ?? json['duration']),
      artworkUrl: _str(json['artwork']).isNotEmpty
          ? ArtworkUrlResolver.upgradePrimary(_str(json['artwork']))
          : (vid.isNotEmpty
              ? 'https://i.ytimg.com/vi/$vid/maxresdefault.jpg'
              : ''),
      relativeStreamPath: _str(json['proxyUrl']).isNotEmpty
          ? _str(json['proxyUrl'])
          : _str(json['streamUrl']),
      isLosslessAvailable: true,
      accentSeed: id.hashCode,
    );
  }

  factory MediaTrack.fromSoundCloudJson(Map<String, dynamic> json) {
    final scId = _int(json['scId'] ?? json['providerId']);
    final id =
        _str(json['id']).isNotEmpty ? _str(json['id']) : 'soundcloud:$scId';
    return MediaTrack(
      id: id,
      title: _str(json['title'], fallback: 'SoundCloud Track'),
      artist: _str(json['artist'], fallback: 'Independent Artist'),
      provider: TrackProvider.soundcloud,
      scId: scId > 0 ? scId : null,
      durationSec: _int(json['durationSec'] ?? json['duration']),
      artworkUrl: ArtworkUrlResolver.upgradePrimary(
        _str(json['artwork'] ?? json['artworkUrl']),
      ),
      relativeStreamPath: _str(json['proxyUrl']).isNotEmpty
          ? _str(json['proxyUrl'])
          : (scId > 0 ? 'api.php?action=sc_stream&id=$scId' : ''),
      accentSeed: id.hashCode,
    );
  }

  factory MediaTrack.fromServerJson(Map<String, dynamic> json) {
    final dbId = _int(json['dbId']);
    final id = _str(json['id']).isNotEmpty ? _str(json['id']) : 'srv_$dbId';
    final url = _str(json['url']);
    return MediaTrack(
      id: id,
      title: _str(json['name'] ?? json['title'], fallback: 'Crate Track'),
      artist: _str(json['artist'], fallback: 'Skift Crate'),
      provider: TrackProvider.server,
      serverDbId: dbId > 0 ? dbId : null,
      durationSec: _num(json['duration']).round(),
      artworkUrl: _str(json['artwork']),
      relativeStreamPath: url.startsWith('http') ? '' : url,
      directStreamUrl: url.startsWith('http') ? url : '',
      isFavorite: json['isFavorite'] == true,
      stemStatus: _str(json['stemStatus'], fallback: 'none'),
      isLosslessAvailable: true,
      accentSeed: id.hashCode,
    );
  }

  static String _str(Object? v, {String fallback = ''}) {
    if (v == null) return fallback;
    final s = v.toString().trim();
    return s.isEmpty ? fallback : s;
  }

  static int _int(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static double _num(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0;
    return 0;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is MediaTrack && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
