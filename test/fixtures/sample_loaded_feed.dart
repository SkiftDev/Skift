import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';

PulseFeedData sampleLoadedFeed() {
  final tracks = List.generate(
    10,
    (i) => MediaTrack(
      id: 'ytm_live_$i',
      videoId: 'vid0000000$i',
      title: 'Live Track $i',
      artist: 'Artist $i',
      provider: TrackProvider.ytmusic,
      durationSec: 180 + i * 5,
      accentSeed: i + 1,
    ),
  );
  return PulseFeedData(
    ytmShelves: [
      MusicShelf(
        title: 'Quick picks',
        subtitle: 'YOUTUBE MUSIC',
        tracks: tracks,
      ),
    ],
    soundCloudTrending: const [],
    serverVaultTracks: const [],
    isFromLiveServer: true,
  );
}
