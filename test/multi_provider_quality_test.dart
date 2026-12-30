import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/quality_picker_sheet.dart';
import 'package:material_ui/material_ui.dart';

/// Builds a valid 42-byte FLAC header (`fLaC` + `STREAMINFO`) for unit testing.
Uint8List _buildFlacHeaderBytes({
  required int sampleRateHz,
  required int channels,
  required int bitDepth,
  required int totalSamples,
}) {
  final bytes = Uint8List(42);
  // Magic 'fLaC'
  bytes[0] = 0x66;
  bytes[1] = 0x4C;
  bytes[2] = 0x61;
  bytes[3] = 0x43;
  // Metadata block header: last=0, type=0 (STREAMINFO), length=34
  bytes[4] = 0x00;
  bytes[5] = 0x00;
  bytes[6] = 0x00;
  bytes[7] = 34;
  // STREAMINFO bytes 10..17 live at file offsets 18..25:
  // 20-bit sampleRate | 3-bit (channels-1) | 5-bit (bitDepth-1) | 36-bit totalSamples
  final chBits = (channels - 1) & 0x07;
  final bdBits = (bitDepth - 1) & 0x1F;
  bytes[18] = (sampleRateHz >> 12) & 0xFF;
  bytes[19] = (sampleRateHz >> 4) & 0xFF;
  bytes[20] = ((sampleRateHz & 0x0F) << 4) | (chBits << 1) | ((bdBits >> 4) & 0x01);
  bytes[21] = ((bdBits & 0x0F) << 4) | ((totalSamples >> 32) & 0x0F);
  bytes[22] = (totalSamples >> 24) & 0xFF;
  bytes[23] = (totalSamples >> 16) & 0xFF;
  bytes[24] = (totalSamples >> 8) & 0xFF;
  bytes[25] = totalSamples & 0xFF;
  return bytes;
}

class _FakeYtClient extends DirectYtMusicClient {
  _FakeYtClient(this.formats);
  final List<ResolvedAudioStream> formats;

  @override
  Future<ResolvedAudioStream?> resolveAudioStream(
    String videoId, {
    StreamQuality quality = StreamQuality.auto,
    bool bypassCache = false,
  }) async {
    if (formats.isEmpty) return null;
    if (quality == StreamQuality.low) return formats.last;
    return formats.first;
  }

  @override
  Future<List<ResolvedAudioStream>> resolveAllAudioFormats(
    String videoId, {
    bool bypassCache = false,
  }) async {
    return formats;
  }
}

class _FakeLosslessClient extends DirectLosslessProvidersClient {
  _FakeLosslessClient({
    this.flacStream,
    this.hiResStream,
    this.hq320Stream,
    this.allStreams = const [],
  });

  final ResolvedAudioStream? flacStream;
  final ResolvedAudioStream? hiResStream;
  final ResolvedAudioStream? hq320Stream;
  final List<ResolvedAudioStream> allStreams;

  @override
  Future<ResolvedAudioStream?> resolveBestLosslessStream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool preferHiRes = false,
    bool bypassCache = false,
    bool progressiveOnly = false,
  }) async {
    if (preferHiRes && hiResStream != null) return hiResStream;
    return flacStream ?? hiResStream;
  }

  @override
  Future<ResolvedAudioStream?> resolveHq320Stream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async {
    return hq320Stream;
  }

  @override
  Future<List<ResolvedAudioStream>> discoverAllProviderStreams({
    void Function(ResolvedAudioStream stream)? onStreamFound,
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async {
    if (onStreamFound != null) allStreams.forEach(onStreamFound);
    return allStreams;
  }
}

class _TestAudioController extends SkiftAudioController {
  _TestAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    required super.losslessClient,
    PlaybackState? initialState,
  }) {
    if (initialState != null) {
      state = initialState;
    }
  }

  ResolvedAudioStream? lastSelectedStream;

  @override
  Future<void> selectTrackStream(ResolvedAudioStream stream) async {
    lastSelectedStream = stream;
    state = state.copyWith(
      activeStream: stream,
      activeStreamSource: stream.telemetrySourceLabel,
      clearQualityFallback: true,
    );
  }

  @override
  Future<void> onQualityPresetChanged(StreamQuality quality) async {
    // Avoid calling native just_audio platform channels in headless widget test.
  }
}

void main() {
  const sampleTrack = MediaTrack(
    id: 'ytm_dQw4w9WgXcQ',
    title: 'Blinding Lights',
    artist: 'The Weeknd',
    provider: TrackProvider.ytmusic,
    videoId: 'dQw4w9WgXcQ',
    durationSec: 200,
  );

  const ytOpusHigh = ResolvedAudioStream(
    id: 'itag:251',
    url: 'https://rr1.googlevideo.com/videoplayback?itag=251',
    mimeType: 'audio/webm',
    codec: 'OPUS',
    source: 'innertube:visionos',
    providerId: 'youtube',
    providerLabel: 'YouTube Music',
    container: 'WEBM',
    bitrateKbps: 134,
    sampleRateHz: 48000,
    tier: 'high',
  );

  const ytOpusLow = ResolvedAudioStream(
    id: 'itag:249',
    url: 'https://rr1.googlevideo.com/videoplayback?itag=249',
    mimeType: 'audio/webm',
    codec: 'OPUS',
    source: 'innertube:visionos',
    providerId: 'youtube',
    providerLabel: 'YouTube Music',
    container: 'WEBM',
    bitrateKbps: 52,
    sampleRateHz: 48000,
    tier: 'low',
  );

  const monochromeFlac = ResolvedAudioStream(
    id: 'flac:monochrome:1001',
    url: 'https://tracks.monochrome.st/track/1001',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'flac_monochrome',
    providerId: 'monochrome',
    providerLabel: 'Monochrome FLAC',
    container: 'FLAC',
    bitrateKbps: 985,
    sampleRateHz: 44100,
    bitDepth: 16,
    contentLength: 24600000,
    isLossless: true,
    isHiRes: false,
    tier: 'lossless',
  );

  const tidalHiRes = ResolvedAudioStream(
    id: 'flac:tidal:2002',
    url: 'https://sp-pr-cf.audio.tidal.com/track-hires.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'flac_tidal',
    providerId: 'tidal',
    providerLabel: 'Tidal Hi-Res',
    container: 'FLAC',
    bitrateKbps: 2840,
    sampleRateHz: 96000,
    bitDepth: 24,
    contentLength: 68400000,
    isLossless: true,
    isHiRes: true,
    tier: 'hires',
  );

  const jioSaavn320 = ResolvedAudioStream(
    id: 'hq:jiosaavn:3003',
    url: 'https://aac.saavncdn.com/blinding_320.mp4',
    mimeType: 'audio/mp4',
    codec: 'AAC-320',
    source: 'hq_jiosaavn',
    providerId: 'jiosaavn',
    providerLabel: 'JioSaavn 320k',
    container: 'M4A',
    bitrateKbps: 320,
    sampleRateHz: 44100,
    contentLength: 8100000,
    isLossless: false,
    isHiRes: false,
    tier: 'hq320',
  );

  group('DirectLosslessProvidersClient pure parsers & matching', () {
    test('parses 16-bit 44.1kHz CD FLAC STREAMINFO header', () {
      final bytes = _buildFlacHeaderBytes(
        sampleRateHz: 44100,
        channels: 2,
        bitDepth: 16,
        totalSamples: 44100 * 200,
      );
      final info = DirectLosslessProvidersClient.parseFlacStreamInfoBytes(
        bytes,
        totalFileSize: 25000000,
      );
      expect(info, isNotNull);
      expect(info!.sampleRateHz, 44100);
      expect(info.channels, 2);
      expect(info.bitDepth, 16);
      expect(info.isHiRes, isFalse);
      expect(info.bitrateKbps, 1000);
    });

    test('parses 24-bit 96kHz Hi-Res FLAC STREAMINFO header', () {
      final bytes = _buildFlacHeaderBytes(
        sampleRateHz: 96000,
        channels: 2,
        bitDepth: 24,
        totalSamples: 96000 * 180,
      );
      final info = DirectLosslessProvidersClient.parseFlacStreamInfoBytes(
        bytes,
        totalFileSize: 64000000,
      );
      expect(info, isNotNull);
      expect(info!.sampleRateHz, 96000);
      expect(info.bitDepth, 24);
      expect(info.isHiRes, isTrue);
    });

    test('rejects non-FLAC bytes', () {
      final bad = Uint8List(42)..setRange(0, 4, [0x49, 0x44, 0x33, 0x03]);
      expect(
        DirectLosslessProvidersClient.parseFlacStreamInfoBytes(bad),
        isNull,
      );
    });

    test('strict candidate matcher accepts clean match and rejects editions/mismatches', () {
      final ok = DirectLosslessProvidersClient.scoreTrackCandidate(
        reqTitle: 'Blinding Lights (Official Audio)',
        reqArtist: 'The Weeknd - Topic',
        reqDurSec: 200,
        candTitle: 'Blinding Lights',
        candArtist: 'The Weeknd',
        candDurSec: 201,
      );
      expect(ok.accepted, isTrue);
      expect(ok.score, greaterThanOrEqualTo(90));

      final remixRejected = DirectLosslessProvidersClient.scoreTrackCandidate(
        reqTitle: 'Blinding Lights',
        reqArtist: 'The Weeknd',
        reqDurSec: 200,
        candTitle: 'Blinding Lights (Chromatics Remix)',
        candArtist: 'The Weeknd',
        candDurSec: 202,
      );
      expect(remixRejected.accepted, isFalse);
      expect(remixRejected.reason, 'edition_mismatch:remix');

      final durRejected = DirectLosslessProvidersClient.scoreTrackCandidate(
        reqTitle: 'Blinding Lights',
        reqArtist: 'The Weeknd',
        reqDurSec: 200,
        candTitle: 'Blinding Lights',
        candArtist: 'The Weeknd',
        candDurSec: 260,
      );
      expect(durRejected.accepted, isFalse);
      expect(durRejected.reason, startsWith('duration_mismatch'));

      final artistRejected = DirectLosslessProvidersClient.scoreTrackCandidate(
        reqTitle: 'Blinding Lights',
        reqArtist: 'The Weeknd',
        reqDurSec: 200,
        candTitle: 'Blinding Lights',
        candArtist: 'Completely Different Singer',
        candDurSec: 200,
      );
      expect(artistRejected.accepted, isFalse);
      expect(artistRejected.reason, 'artist_mismatch');
    });

    test('parses Tidal MPEG-DASH MPD manifest with 24-bit Hi-Res & 16-bit FLAC', () {
      const mpdXml = '''<?xml version='1.0' encoding='UTF-8'?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" mediaPresentationDuration="PT3M48.131S">
  <Period id="0">
    <AdaptationSet id="0" contentType="audio" mimeType="audio/mp4">
      <Representation id="AACLC" codecs="mp4a.40.2" bandwidth="321988" audioSamplingRate="44100"/>
      <Representation id="FLAC,44100,16" codecs="flac" bandwidth="911102" audioSamplingRate="44100">
        <AudioChannelConfiguration value="2"/>
        <SegmentTemplate initialization="https://sp-ad-fa.audio.tidal.com/mediatracks/cd/0.mp4?a=1&amp;b=2" media="https://sp-ad-fa.audio.tidal.com/mediatracks/cd/\$Number\$.mp4"/>
      </Representation>
      <Representation id="FLAC_HIRES,44100,24" codecs="flac" bandwidth="1613387" audioSamplingRate="44100">
        <AudioChannelConfiguration value="2"/>
        <SegmentTemplate initialization="https://sp-ad-fa.audio.tidal.com/mediatracks/hr/0.mp4?a=1&amp;b=2" media="https://sp-ad-fa.audio.tidal.com/mediatracks/hr/\$Number\$.mp4"/>
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>''';

      final hiRes = DirectLosslessProvidersClient.parseDashFlacManifest(
        mpdXml,
        preferHiRes: true,
      );
      expect(hiRes, isNotNull);
      expect(hiRes!.streamInfo.bitDepth, 24);
      expect(hiRes.streamInfo.sampleRateHz, 44100);
      expect(hiRes.streamInfo.bitrateKbps, 1613);
      expect(hiRes.streamInfo.isHiRes, isTrue);
      expect(hiRes.streamInfo.durationSec, closeTo(228.131, 0.01));
      expect(
        hiRes.initSegmentUrl,
        'https://sp-ad-fa.audio.tidal.com/mediatracks/hr/0.mp4?a=1&b=2',
      );

      final cd = DirectLosslessProvidersClient.parseDashFlacManifest(
        mpdXml,
        preferHiRes: false,
      );
      expect(cd, isNotNull);
      expect(cd!.streamInfo.bitDepth, 16);
      expect(cd.streamInfo.isHiRes, isFalse);
      expect(cd.streamInfo.bitrateKbps, 911);
    });

    test('buildRemoteAudioSource chooses DashAudioSource for Tidal MPD streams', () {
      final src = SkiftAudioController.buildRemoteAudioSource(
        uri: Uri.parse('https://im-fa.manifest.tidal.com/1/manifests/test.mpd?token=abc'),
        isDash: true,
        forWeb: false,
      );
      expect(src, isA<DashAudioSource>());
    });
  });

  group('Multi-provider quality routing (off YouTube for FLAC / 320k)', () {
    test('switches source OFF YouTube to Monochrome FLAC when Lossless is selected', () async {
      final ctrl = SkiftAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(quality: StreamQuality.lossless),
        ytMusicClient: _FakeYtClient(const [ytOpusHigh, ytOpusLow]),
        soundCloudClient: DirectSoundCloudClient(),
        losslessClient: _FakeLosslessClient(
          flacStream: monochromeFlac,
          hiResStream: tidalHiRes,
          hq320Stream: jioSaavn320,
        ),
      );
      addTearDown(ctrl.dispose);

      final res = await ctrl.resolveStreamCandidatesForTrack(
        sampleTrack,
        quality: StreamQuality.lossless,
      );
      expect(res.candidates, isNotEmpty);
      expect(res.candidates.first.isLossless, isTrue);
      expect(res.candidates.first.isNonYoutubeProvider, isTrue);
      expect(res.candidates.first.resolvedProviderId, 'monochrome');
      expect(res.fallbackNotice, isNull);
    });

    test('switches source OFF YouTube to Tidal 24-bit Hi-Res when Hi-Res is selected', () async {
      final ctrl = SkiftAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(quality: StreamQuality.hires),
        ytMusicClient: _FakeYtClient(const [ytOpusHigh, ytOpusLow]),
        soundCloudClient: DirectSoundCloudClient(),
        losslessClient: _FakeLosslessClient(
          flacStream: monochromeFlac,
          hiResStream: tidalHiRes,
          hq320Stream: jioSaavn320,
        ),
      );
      addTearDown(ctrl.dispose);

      final res = await ctrl.resolveStreamCandidatesForTrack(
        sampleTrack,
        quality: StreamQuality.hires,
      );
      expect(res.candidates.first.isHiRes, isTrue);
      expect(res.candidates.first.resolvedProviderId, 'tidal');
      expect(res.candidates.first.bitDepth, 24);
      expect(res.candidates.first.sampleRateHz, 96000);
    });

    test('switches source OFF YouTube to JioSaavn 320k when hq320 is selected', () async {
      final ctrl = SkiftAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(quality: StreamQuality.hq320),
        ytMusicClient: _FakeYtClient(const [ytOpusHigh, ytOpusLow]),
        soundCloudClient: DirectSoundCloudClient(),
        losslessClient: _FakeLosslessClient(hq320Stream: jioSaavn320),
      );
      addTearDown(ctrl.dispose);

      final res = await ctrl.resolveStreamCandidatesForTrack(
        sampleTrack,
        quality: StreamQuality.hq320,
      );
      expect(res.candidates.first.resolvedProviderId, 'jiosaavn');
      expect(res.candidates.first.bitrateKbps, 320);
      expect(res.fallbackNotice, isNull);
    });

    test('reports honest fallback when FLAC is unavailable on lossless providers', () async {
      final ctrl = SkiftAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(quality: StreamQuality.lossless),
        ytMusicClient: _FakeYtClient(const [ytOpusHigh]),
        soundCloudClient: DirectSoundCloudClient(),
        losslessClient: _FakeLosslessClient(),
      );
      addTearDown(ctrl.dispose);

      final res = await ctrl.resolveStreamCandidatesForTrack(
        sampleTrack,
        quality: StreamQuality.lossless,
      );
      expect(res.candidates.first.resolvedProviderId, 'youtube');
      expect(res.fallbackNotice, contains('FLAC unavailable'));
    });

    test('uses YouTube Opus directly for Auto / Low presets', () async {
      final ctrl = SkiftAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(quality: StreamQuality.auto),
        ytMusicClient: _FakeYtClient(const [ytOpusHigh, ytOpusLow]),
        soundCloudClient: DirectSoundCloudClient(),
        losslessClient: _FakeLosslessClient(flacStream: monochromeFlac),
      );
      addTearDown(ctrl.dispose);

      final autoRes = await ctrl.resolveStreamCandidatesForTrack(
        sampleTrack,
        quality: StreamQuality.auto,
      );
      expect(autoRes.candidates.first.resolvedProviderId, 'youtube');
      expect(autoRes.candidates.first.bitrateKbps, 134);

      final lowRes = await ctrl.resolveStreamCandidatesForTrack(
        sampleTrack,
        quality: StreamQuality.low,
      );
      expect(lowRes.candidates.first.resolvedProviderId, 'youtube');
      expect(lowRes.candidates.first.bitrateKbps, 52);
    });
  });

  group('QualityPickerSheet UI', () {
    testWidgets('lists multi-provider streams and switches off YouTube to FLAC on tap', (tester) async {
      late _TestAudioController audioCtrl;

      final container = ProviderContainer(
        overrides: [
          directYtMusicClientProvider.overrideWithValue(
            _FakeYtClient(const [ytOpusHigh, ytOpusLow]),
          ),
          directLosslessProvidersClientProvider.overrideWithValue(
            _FakeLosslessClient(
              flacStream: monochromeFlac,
              hiResStream: tidalHiRes,
              hq320Stream: jioSaavn320,
              allStreams: const [tidalHiRes, monochromeFlac, jioSaavn320],
            ),
          ),
          audioControllerProvider.overrideWith((ref) {
            audioCtrl = _TestAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: ref.read(directYtMusicClientProvider),
              soundCloudClient: DirectSoundCloudClient(),
              losslessClient: ref.read(directLosslessProvidersClientProvider),
              initialState: const PlaybackState(
                currentTrack: sampleTrack,
                activeStream: ytOpusHigh,
                activeStreamSource: 'OPUS · 134k · 48kHz · YouTube',
              ),
            );
            return audioCtrl;
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: QualityPickerSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Shows verified streams from Tidal, Monochrome, JioSaavn & YouTube
      expect(find.byKey(const Key('quality_picker_sheet')), findsOneWidget);
      expect(find.text('5 verified'), findsOneWidget);
      expect(
        find.byKey(Key('quality_stream_row_${tidalHiRes.stableId}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('quality_stream_row_${monochromeFlac.stableId}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('quality_stream_row_${ytOpusHigh.stableId}')),
        findsOneWidget,
      );

      // Sound source labels align vertically on the exact same left X coordinate
      final tidalDx = tester
          .getTopLeft(
            find.byKey(Key('quality_stream_source_${tidalHiRes.stableId}')),
          )
          .dx;
      final monoDx = tester
          .getTopLeft(
            find.byKey(Key('quality_stream_source_${monochromeFlac.stableId}')),
          )
          .dx;
      final ytDx = tester
          .getTopLeft(
            find.byKey(Key('quality_stream_source_${ytOpusHigh.stableId}')),
          )
          .dx;
      expect(tidalDx, closeTo(monoDx, 0.5));
      expect(monoDx, closeTo(ytDx, 0.5));

      // Tap Tidal Hi-Res FLAC stream -> switches active stream OFF YouTube
      await tester.tap(
        find.byKey(Key('quality_stream_row_${tidalHiRes.stableId}')),
      );
      await tester.pumpAndSettle();

      expect(audioCtrl.lastSelectedStream?.resolvedProviderId, 'tidal');
      expect(audioCtrl.lastSelectedStream?.isHiRes, isTrue);
      expect(
        container.read(audioControllerProvider).activeStream?.isNonYoutubeProvider,
        isTrue,
      );

      // Scroll down to select Lossless FLAC default preset
      final presetFinder = find.byKey(const Key('quality_preset_lossless'));
      await tester.dragUntilVisible(
        presetFinder,
        find.byType(ListView),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(presetFinder);
      await tester.pumpAndSettle();
      expect(container.read(audioFxProvider).quality, StreamQuality.lossless);
    });
  });
}
