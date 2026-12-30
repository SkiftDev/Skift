import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/spatial_stream_policy.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/audio_quality_catalog.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/http_addon_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/audio_provider_extensions_controller.dart';

class _RecordingAddonAdapter implements HttpClientAdapter {
  _RecordingAddonAdapter(this.handler);

  final ResponseBody Function(Uri uri) handler;
  final List<Uri> requestedUris = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestedUris.add(options.uri);
    return handler(options.uri);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  tearDown(() {
    AudioProviderExtensionsController.setTestOverrides(
      preferLosslessFirst: false,
      builtInEnabled: const {
        'ytmusic': true,
        'tidal': true,
        'arcod': true,
        'monochrome': true,
        'kuwo': true,
        'jiosaavn': true,
      },
      enabledAddons: const [],
      spatialMode: SpatialStreamMode.auto,
      spatialSupport: const SpatialCodecSupport(),
      directUsbActive: false,
    );
  });

  group('SpatialFormatClassifier', () {
    test('identifies Atmos, E-AC-3, AC-4, and Sony 360RA without false hits', () {
      expect(
        SpatialFormatClassifier.classify(
          audioModes: const ['DOLBY_ATMOS'],
          quality: 'LOW',
        ),
        'ATMOS',
      );
      expect(
        SpatialFormatClassifier.classify(mimeType: 'audio/eac3-joc'),
        'ATMOS',
      );
      expect(
        SpatialFormatClassifier.classify(codec: 'ec-3'),
        'EC-3',
      );
      expect(
        SpatialFormatClassifier.classify(mimeType: 'audio/ac4'),
        'AC-4',
      );
      expect(
        SpatialFormatClassifier.classify(audioModes: const ['SONY_360RA']),
        '360RA',
      );
      expect(
        SpatialFormatClassifier.classify(
          codec: 'flac',
          quality: 'HI_RES_LOSSLESS',
          format: 'atmosphere',
        ),
        '',
      );
    });
  });

  group('SpatialStreamPolicy', () {
    const withJoc = SpatialCodecSupport(
      eac3JocDecoder: true,
      decoderNames: ['c2.dolby.eac3.decoder'],
      probed: true,
    );
    const noDecoder = SpatialCodecSupport(probed: true);

    test('gates auto mode on decoder and direct USB DAC state', () {
      expect(
        SpatialStreamPolicy.shouldRequestSpatial(
          mode: SpatialStreamMode.off,
          support: withJoc,
        ),
        isFalse,
      );
      expect(
        SpatialStreamPolicy.shouldRequestSpatial(
          mode: SpatialStreamMode.auto,
          support: noDecoder,
        ),
        isFalse,
      );
      expect(
        SpatialStreamPolicy.shouldRequestSpatial(
          mode: SpatialStreamMode.auto,
          support: withJoc,
          directUsbActive: true,
        ),
        isFalse,
      );
      expect(
        SpatialStreamPolicy.shouldRequestSpatial(
          mode: SpatialStreamMode.auto,
          support: withJoc,
        ),
        isTrue,
      );
    });

    test('force mode bypasses missing decoder and USB DAC mode', () {
      expect(
        SpatialStreamPolicy.shouldRequestSpatial(
          mode: SpatialStreamMode.force,
          support: noDecoder,
          directUsbActive: true,
        ),
        isTrue,
      );
      expect(
        SpatialStreamPolicy.canAcceptSpatialFormat(
          spatialFormat: 'ATMOS',
          mode: SpatialStreamMode.force,
          support: noDecoder,
        ),
        isTrue,
      );
    });

    test('rejects unexpected spatial stream when stereo requested or mode off', () {
      expect(
        SpatialStreamPolicy.shouldRejectUnexpectedSpatial(
          stereoOnly: true,
          mode: SpatialStreamMode.force,
          responseIsSpatial: true,
        ),
        isTrue,
      );
      expect(
        SpatialStreamPolicy.shouldRejectUnexpectedSpatial(
          stereoOnly: false,
          mode: SpatialStreamMode.off,
          responseIsSpatial: true,
        ),
        isTrue,
      );
      expect(
        SpatialStreamPolicy.shouldRejectUnexpectedSpatial(
          stereoOnly: false,
          mode: SpatialStreamMode.auto,
          responseIsSpatial: true,
        ),
        isFalse,
      );
    });
  });

  group('AddonSpatialNegotiator', () {
    test('overrides addon defaulting to off when spatial requested', () {
      final params = <String, String>{'atmos': 'off'};
      AddonSpatialNegotiator.applyToQueryParams(
        params: params,
        declaredSettings: const [
          SpatialSettingDescriptor(
            key: 'atmos',
            defaultValue: 'off',
            optionValues: ['off', 'auto', 'always'],
          ),
        ],
        requestSpatial: true,
        stereoOnly: false,
      );
      expect(params['atmos'], 'auto');
    });

    test('forces off when addon defaults to on and mode declines spatial', () {
      final params = <String, String>{'atmos': 'always'};
      AddonSpatialNegotiator.applyToQueryParams(
        params: params,
        declaredSettings: const [
          SpatialSettingDescriptor(
            key: 'atmos',
            defaultValue: 'always',
            optionValues: ['always', 'stereo'],
          ),
        ],
        requestSpatial: false,
        stereoOnly: false,
      );
      expect(params['atmos'], 'stereo');
    });

    test('omits undeclared key on stereo and sends atmos=auto when enabled', () {
      final offParams = <String, String>{'quality': 'LOSSLESS'};
      AddonSpatialNegotiator.applyToQueryParams(
        params: offParams,
        declaredSettings: const [],
        requestSpatial: false,
        stereoOnly: false,
      );
      expect(offParams.containsKey('atmos'), isFalse);

      final onParams = <String, String>{'quality': 'LOSSLESS'};
      AddonSpatialNegotiator.applyToQueryParams(
        params: onParams,
        declaredSettings: const [],
        requestSpatial: true,
        stereoOnly: false,
      );
      expect(onParams['atmos'], 'auto');
    });
  });

  group('End-to-end addon Dolby Atmos probing', () {
    test('requests Atmos when enabled even if addon defaults to off', () async {
      final adapter = _RecordingAddonAdapter((uri) {
        if (uri.path == '/manifest.json') {
          return ResponseBody.fromString(
            jsonEncode({
              'id': 'spatial-test',
              'name': 'Spatial Test',
              'resources': ['search', 'stream'],
              'settings': [
                {
                  'key': 'atmos',
                  'default': 'off',
                  'options': [
                    {'value': 'off', 'label': 'Stereo'},
                    {'value': 'auto', 'label': 'Auto'},
                  ],
                },
              ],
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        if (uri.path == '/search') {
          return ResponseBody.fromString(
            jsonEncode({
              'tracks': [
                {
                  'id': 'atm-1',
                  'title': 'Blinding Lights',
                  'artist': 'The Weeknd',
                  'duration': 200,
                  'audioQuality': 'LOW',
                  'audioModes': ['DOLBY_ATMOS'],
                },
              ],
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        if (uri.path == '/stream/atm-1') {
          return ResponseBody.fromString(
            jsonEncode({
              'url': 'https://cdn.example.com/blinding-lights.mp4',
              'codec': 'eac3-joc',
              'mimeType': 'audio/eac3-joc',
              'bitrate': 768000,
              'sampleRate': 48000,
              'encrypted': false,
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        return ResponseBody.fromString('{}', 404);
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final addonClient = HttpAddonClient(dio: dio);
      final manifest = await addonClient.fetchManifest('https://addon.spatial');

      AudioProviderExtensionsController.setTestOverrides(
        builtInEnabled: const {
          'ytmusic': false,
          'tidal': false,
          'arcod': false,
          'monochrome': false,
          'kuwo': false,
          'jiosaavn': false,
        },
        enabledAddons: [
          InstalledHttpAddon(
            baseUrl: 'https://addon.spatial',
            manifest: manifest,
            enabled: true,
            addedAtIso: '2026-12-25T00:00:00Z',
          ),
        ],
        spatialMode: SpatialStreamMode.auto,
        spatialSupport: const SpatialCodecSupport(
          eac3JocDecoder: true,
          probed: true,
        ),
      );

      final client = DirectLosslessProvidersClient(
        dio: dio,
        addonClient: addonClient,
      );
      final stream = await client.resolvePreferredSpatialStream(
        title: 'Blinding Lights',
        artist: 'The Weeknd',
        durationSec: 200,
        bypassCache: true,
      );

      expect(stream, isNotNull);
      expect(stream!.isSpatial, isTrue);
      expect(stream.spatialFormat, 'ATMOS');
      expect(stream.compactBadge, 'ATMOS');
      expect(stream.mimeType, 'audio/eac3-joc');

      final searchUri =
          adapter.requestedUris.firstWhere((u) => u.path == '/search');
      final streamUri =
          adapter.requestedUris.firstWhere((u) => u.path == '/stream/atm-1');
      expect(searchUri.queryParameters['atmos'], 'auto');
      expect(streamUri.queryParameters['atmos'], 'auto');

      final bundle = TrackQualityBundle(
        trackId: 't1',
        requestedQuality: StreamQuality.auto,
        formats: [stream],
      );
      expect(bundle.hasSpatial, isTrue);
      expect(bundle.spatialFormats.single.isSpatial, isTrue);
    });

    test('forces atmos off when mode is off and drops unexpected Atmos stream',
        () async {
      final adapter = _RecordingAddonAdapter((uri) {
        if (uri.path == '/manifest.json') {
          return ResponseBody.fromString(
            jsonEncode({
              'id': 'always-on-addon',
              'name': 'Always On Addon',
              'resources': ['search', 'stream'],
              'settings': [
                {
                  'key': 'atmos',
                  'default': 'true',
                  'options': [
                    {'value': 'true', 'label': 'On'},
                    {'value': 'false', 'label': 'Off'},
                  ],
                },
              ],
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        if (uri.path == '/search') {
          return ResponseBody.fromString(
            jsonEncode({
              'tracks': [
                {
                  'id': 'trk-9',
                  'title': 'Starboy',
                  'artist': 'The Weeknd',
                  'duration': 230,
                },
              ],
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        if (uri.path == '/stream/trk-9') {
          return ResponseBody.fromString(
            jsonEncode({
              'url': 'https://cdn.example.com/starboy-atmos.mp4',
              'atmos': true,
              'codec': 'eac3-joc',
              'encrypted': false,
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        return ResponseBody.fromString('{}', 404);
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final addonClient = HttpAddonClient(dio: dio);
      final manifest = await addonClient.fetchManifest('https://addon.on');

      AudioProviderExtensionsController.setTestOverrides(
        builtInEnabled: const {
          'ytmusic': false,
          'tidal': false,
          'arcod': false,
          'monochrome': false,
          'kuwo': false,
          'jiosaavn': false,
        },
        enabledAddons: [
          InstalledHttpAddon(
            baseUrl: 'https://addon.on',
            manifest: manifest,
            enabled: true,
            addedAtIso: '2026-12-25T00:00:00Z',
          ),
        ],
        spatialMode: SpatialStreamMode.off,
        spatialSupport: const SpatialCodecSupport(
          eac3JocDecoder: true,
          probed: true,
        ),
      );

      final client = DirectLosslessProvidersClient(
        dio: dio,
        addonClient: addonClient,
      );
      final streams = await client.discoverAllProviderStreams(
        title: 'Starboy',
        artist: 'The Weeknd',
        durationSec: 230,
        bypassCache: true,
      );

      expect(streams, isEmpty);
      final searchUri =
          adapter.requestedUris.firstWhere((u) => u.path == '/search');
      final streamUri =
          adapter.requestedUris.firstWhere((u) => u.path == '/stream/trk-9');
      expect(searchUri.queryParameters['atmos'], 'false');
      expect(streamUri.queryParameters['atmos'], 'false');
    });

    test('AudioServiceCapabilities maps Android decoder flags into policy snapshot',
        () {
      final caps = AudioServiceCapabilities.fromMap({
        'eac3JocSupported': false,
        'ac4Supported': false,
        'eac3JocDecoderSupported': true,
        'eac3DecoderSupported': true,
        'ac4DecoderSupported': false,
        'spatialDecoderNames': ['c2.dolby.eac3.decoder'],
      });
      final support = caps.toSpatialCodecSupport();
      expect(support.probed, isTrue);
      expect(support.canPlayDolbyAtmos, isTrue);
      expect(support.canPlayAc4, isFalse);
      expect(support.decoderNames, ['c2.dolby.eac3.decoder']);
    });

    test('ResolvedAudioStream renders Dolby Atmos badge and spec summary', () {
      const stream = ResolvedAudioStream(
        url: 'https://cdn.example.com/a.mp4',
        mimeType: 'audio/eac3-joc',
        codec: 'EAC3-JOC',
        source: 'addon_demo',
        providerId: 'addon:demo',
        providerLabel: 'Demo',
        bitrateKbps: 768,
        sampleRateHz: 48000,
        isSpatial: true,
        spatialFormat: 'ATMOS',
        tier: 'spatial',
      );
      expect(stream.compactBadge, 'ATMOS');
      expect(stream.specSummary, 'ATMOS · 768k · 48kHz');
    });
  });
}
