import 'media_track.dart';

/// Broadcast country entry returned by Radio Browser `/json/countries`.
class RadioCountryEntry {
  const RadioCountryEntry({
    required this.code,
    required this.name,
    this.stationCount = 0,
  });

  final String code;
  final String name;
  final int stationCount;

  factory RadioCountryEntry.fromJson(Map<String, dynamic> json) {
    final code = (json['iso_3166_1'] ?? json['code'] ?? '')
        .toString()
        .trim()
        .toUpperCase();
    final name = (json['name'] ?? code).toString().trim();
    return RadioCountryEntry(
      code: code,
      name: name.isEmpty ? code : name,
      stationCount: RadioStation.parseInt(
        json['stationcount'] ?? json['stationCount'],
      ),
    );
  }

  static const List<RadioCountryEntry> curated = [
    RadioCountryEntry(code: 'PH', name: 'The Philippines'),
    RadioCountryEntry(code: '', name: 'Worldwide'),
    RadioCountryEntry(code: 'US', name: 'United States'),
    RadioCountryEntry(code: 'GB', name: 'United Kingdom'),
    RadioCountryEntry(code: 'JP', name: 'Japan'),
    RadioCountryEntry(code: 'KR', name: 'South Korea'),
    RadioCountryEntry(code: 'DE', name: 'Germany'),
    RadioCountryEntry(code: 'FR', name: 'France'),
    RadioCountryEntry(code: 'AU', name: 'Australia'),
    RadioCountryEntry(code: 'CA', name: 'Canada'),
    RadioCountryEntry(code: 'SG', name: 'Singapore'),
    RadioCountryEntry(code: 'ID', name: 'Indonesia'),
    RadioCountryEntry(code: 'BR', name: 'Brazil'),
    RadioCountryEntry(code: 'IN', name: 'India'),
    RadioCountryEntry(code: 'IT', name: 'Italy'),
    RadioCountryEntry(code: 'ES', name: 'Spain'),
  ];
}

/// Live radio station model mapped directly to `levyra_radio_normalize_station`
/// in `audio_features.php` and `radio-player.js`.
class RadioStation {
  RadioStation({
    required this.uuid,
    required this.name,
    required this.streamUrl,
    this.proxyUrl = '',
    this.favicon = '',
    this.homepage = '',
    this.country = '',
    this.countryCode = '',
    this.state = '',
    this.city = '',
    this.lat,
    this.lng,
    this.language = '',
    this.codec = '',
    this.bitrate = 0,
    this.tags = const [],
    this.votes = 0,
    this.clicks = 0,
    this.isCustom = false,
  });

  final String uuid;
  final String name;
  final String streamUrl;
  final String proxyUrl;
  final String favicon;
  final String homepage;
  final String country;
  final String countryCode;
  final String state;
  final String city;
  final double? lat;
  final double? lng;
  final String language;
  final String codec;
  final int bitrate;
  final List<String> tags;
  final int votes;
  final int clicks;
  final bool isCustom;

  String get stableKey =>
      uuid.isNotEmpty ? uuid : (streamUrl.isNotEmpty ? streamUrl : name);

  String get locationLabel {
    final place = city.isNotEmpty ? city : state;
    if (place.isNotEmpty && country.isNotEmpty && place != country) {
      return '$place, $country';
    }
    if (country.isNotEmpty) return country;
    if (place.isNotEmpty) return place;
    return isCustom ? 'Custom Stream' : 'Global Broadcast';
  }

  String get techSpec {
    final c = codec.trim().toUpperCase();
    if (c.isNotEmpty && bitrate > 0) return '$c ${bitrate}k';
    if (bitrate > 0) return '${bitrate}k';
    if (c.isNotEmpty) return c;
    return 'LIVE';
  }

  String get subtitle {
    final parts = <String>[];
    if (locationLabel.isNotEmpty) parts.add(locationLabel);
    if (codec.isNotEmpty && bitrate > 0) {
      parts.add('${codec.toUpperCase()} ${bitrate}k');
    } else if (tags.isNotEmpty) {
      parts.add(tags.first);
    }
    return parts.isEmpty ? 'Global Live Broadcast' : parts.join(' · ');
  }

  /// Builds a pure 1.0x direct-stream [MediaTrack] so mobile devices play live
  /// broadcasts directly without requiring a local PHP proxy.
  MediaTrack toMediaTrack([String baseUrl = '']) {
    final direct = streamUrl.trim();
    final resolvedUrl = direct.isNotEmpty
        ? direct
        : (proxyUrl.isNotEmpty && baseUrl.isNotEmpty
            ? '$baseUrl/${proxyUrl.startsWith('/') ? proxyUrl.substring(1) : proxyUrl}'
            : '');
    return MediaTrack(
      id: 'radio_$stableKey',
      title: name,
      artist: subtitle,
      provider: TrackProvider.radio,
      artworkUrl: favicon,
      directStreamUrl: resolvedUrl,
      isLive: true,
      accentSeed: stableKey.hashCode,
    );
  }

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'name': name,
        'streamUrl': streamUrl,
        'proxyUrl': proxyUrl,
        'favicon': favicon,
        'homepage': homepage,
        'country': country,
        'countryCode': countryCode,
        'state': state,
        'city': city,
        'lat': lat,
        'lng': lng,
        'language': language,
        'codec': codec,
        'bitrate': bitrate,
        'tags': tags,
        'votes': votes,
        'clicks': clicks,
        'isCustom': isCustom,
      };

  factory RadioStation.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final tags = <String>[];
    if (rawTags is List) {
      for (final item in rawTags) {
        final s = item?.toString().trim() ?? '';
        if (s.isNotEmpty) tags.add(s);
      }
    } else if (rawTags is String && rawTags.trim().isNotEmpty) {
      for (final part in rawTags.split(',')) {
        final s = part.trim();
        if (s.isNotEmpty && !tags.contains(s)) tags.add(s);
        if (tags.length >= 8) break;
      }
    }

    final resolved = (json['url_resolved'] ?? '').toString().trim();
    final rawUrl = (json['streamUrl'] ?? json['url'] ?? '').toString().trim();
    final streamUrl = resolved.isNotEmpty ? resolved : rawUrl;
    final uuid = (json['uuid'] ?? json['stationuuid'] ?? '').toString().trim();
    final stateStr = (json['state'] ?? '').toString().trim();
    final cityStr = (json['city'] ?? stateStr).toString().trim();

    double? parseCoord(Object? raw, double minVal, double maxVal) {
      double? v;
      if (raw is num) {
        v = raw.toDouble();
      } else if (raw is String) {
        v = double.tryParse(raw.trim());
      }
      if (v == null || !v.isFinite || v < minVal || v > maxVal) return null;
      return v;
    }

    var lat = parseCoord(json['lat'] ?? json['geoLat'] ?? json['geo_lat'], -90, 90);
    var lng = parseCoord(
      json['lng'] ?? json['geoLong'] ?? json['geo_long'],
      -180,
      180,
    );
    if (lat == 0.0 && lng == 0.0) {
      lat = null;
      lng = null;
    }

    return RadioStation(
      uuid: uuid.isEmpty ? 'st_${streamUrl.hashCode}' : uuid,
      name: (json['name'] ?? 'Live Station').toString().trim(),
      streamUrl: streamUrl,
      proxyUrl: (json['proxyUrl'] ?? '').toString().trim(),
      favicon: (json['favicon'] ?? '').toString().trim(),
      homepage: (json['homepage'] ?? '').toString().trim(),
      country: (json['country'] ?? '').toString().trim(),
      countryCode: (json['countryCode'] ?? json['countrycode'] ?? '')
          .toString()
          .trim()
          .toUpperCase(),
      state: stateStr,
      city: cityStr,
      lat: lat,
      lng: lng,
      language: (json['language'] ?? '').toString().trim(),
      codec: (json['codec'] ?? 'MP3').toString().trim().toUpperCase(),
      bitrate: parseInt(json['bitrate']),
      tags: tags,
      votes: parseInt(json['votes']),
      clicks: parseInt(json['clicks'] ?? json['clickcount']),
      isCustom: json['isCustom'] == true,
    );
  }

  static int parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
