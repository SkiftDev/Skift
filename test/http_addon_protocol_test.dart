import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/http_addon_client.dart';
import 'package:skift_app/core/providers/audio_provider_extensions_controller.dart';

class _FakeAddonAdapter implements HttpClientAdapter {
  _FakeAddonAdapter(this.handlers);

  final Map<String, String> handlers;
  final List<Uri> requestedUris = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestedUris.add(options.uri);
    final key = options.uri.path;
    final body = handlers[key];
    if (body == null) {
      return ResponseBody.fromString('{"error":"not found"}', 404);
    }
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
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
    );
  });

  group('HttpAddonClient protocol parsing & URL normalization', () {
    test('normalizes trailing slashes and /manifest.json suffix', () {
      expect(
        HttpAddonClient.normalizeBaseUrl('https://demo.addon/api/manifest.json/'),
        'https://demo.addon/api',
      );
      expect(
        HttpAddonClient.normalizeBaseUrl('  https://demo.addon/// '),
        'https://demo.addon',
      );
      expect(HttpAddonClient.isValidAddonUrl('https://demo.addon'), isTrue);
      expect(HttpAddonClient.isValidAddonUrl('not-a-url'), isFalse);
    });

    test('validates manifest, quality options, and settings params', () {
      final manifest = HttpAddonClient.parseManifestJson(
        jsonEncode({
          'id': 'studio-flac',
          'name': 'Studio FLAC',
          'version': '1.2.0',
          'resources': ['search', 'stream'],
          'searchMetadata': true,
          'settings': [
            {
              'key': 'quality',
              'default': 'high',
              'options': [
                {'value': 'hires', 'label': 'Hi-Res 24-bit'},
                {'value': 'lossless', 'label': 'CD FLAC'},
                {'value': 'high', 'label': '320k'},
              ],
            },
            {'key': 'region', 'default': 'US'},
          ],
        }),
      );

      expect(manifest.id, 'studio-flac');
      expect(manifest.displayName, 'Studio FLAC');
      expect(manifest.qualityOptions.length, 3);

      final params = HttpAddonClient.buildSettingsParams(
        manifest: manifest,
        tier: HttpAddonClient.tierLossless,
      );
      expect(params['region'], 'US');
      expect(params['quality'], 'hires');
    });

    test('rejects manifest missing id and rejects encrypted streams', () {
      expect(
        () => HttpAddonClient.parseManifestJson('{"name":"No ID"}'),
        throwsFormatException,
      );
      final encStream = HttpAddonClient.parseStreamJson(
        '{"url":"https://cdn/track.mp4","encrypted":"widevine"}',
      );
      expect(encStream?.encrypted, isTrue);

      final clearStream = HttpAddonClient.parseStreamJson(
        '{"url":"https://cdn/track.flac","codec":"flac","bitDepth":24,"sampleRate":96000,"bitrate":3120000,"encrypted":false}',
      );
      expect(clearStream?.encrypted, isFalse);
      expect(clearStream?.isHiRes, isTrue);
      expect(clearStream?.bitrateKbps, 3120);
    });
  });

  group('DirectLosslessProvidersClient live HTTP addon probing', () {
    test('probes enabled HTTP addon and respects disabled built-in toggles',
        () async {
      final adapter = _FakeAddonAdapter({
        '/manifest.json': jsonEncode({
          'id': 'custom-hifi',
          'name': 'Custom HiFi',
          'version': '1.0.0',
          'resources': ['search', 'stream'],
          'searchMetadata': true,
        }),
        '/search': jsonEncode({
          'tracks': [
            {
              'id': 'trk-42',
              'title': 'Midnight City',
              'artist': 'M83',
              'duration': 243,
              'audioQuality': 'HI_RES_LOSSLESS',
            },
          ],
        }),
        '/stream/trk-42': jsonEncode({
          'url': 'https://cdn.example.com/midnight-city.flac',
          'codec': 'flac',
          'format': 'flac',
          'bitDepth': 24,
          'sampleRate': 96000,
          'bitrate': 2940000,
          'encrypted': false,
        }),
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final addonClient = HttpAddonClient(dio: dio);
      final manifest = await addonClient.fetchManifest('https://addon.test');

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
            baseUrl: 'https://addon.test',
            manifest: manifest,
            enabled: true,
            addedAtIso: '2026-12-21T00:00:00Z',
          ),
        ],
      );

      final client = DirectLosslessProvidersClient(
        dio: dio,
        addonClient: addonClient,
      );
      final streams = await client.discoverAllProviderStreams(
        title: 'Midnight City',
        artist: 'M83',
        durationSec: 243,
        bypassCache: true,
      );

      expect(streams.length, 1);
      expect(streams.first.providerId, 'addon:custom-hifi');
      expect(streams.first.shortProviderName, 'Custom HiFi');
      expect(streams.first.isHiRes, isTrue);
      expect(streams.first.bitDepth, 24);
      expect(streams.first.sampleRateHz, 96000);
      expect(streams.first.url, 'https://cdn.example.com/midnight-city.flac');
    });
  });
}
