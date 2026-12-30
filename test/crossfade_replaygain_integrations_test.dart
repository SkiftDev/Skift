import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/crossfade_replaygain.dart';
import 'package:skift_app/core/integrations/discord_rpc_service.dart';
import 'package:skift_app/core/integrations/discord_web_auth_service.dart';
import 'package:skift_app/core/integrations/scrobbler_service.dart';
import 'package:skift_app/core/models/media_track.dart';

Uint8List _buildMinimalId3v23(List<(String, String)> txxxFrames) {
  final body = BytesBuilder();
  for (final (k, v) in txxxFrames) {
    final payload = BytesBuilder()
      ..addByte(3) // UTF-8
      ..add(utf8.encode(k))
      ..addByte(0)
      ..add(utf8.encode(v));
    final payloadBytes = payload.toBytes();
    final hdr = ByteData(10);
    body.add(ascii.encode('TXXX'));
    hdr.setUint32(4, payloadBytes.length, Endian.big);
    body.add(hdr.buffer.asUint8List(4, 6));
    body.add(payloadBytes);
  }
  final bodyBytes = body.toBytes();
  final size = bodyBytes.length;
  final out = BytesBuilder()
    ..add(ascii.encode('ID3'))
    ..addByte(3) // v2.3
    ..addByte(0)
    ..addByte(0)
    ..addByte((size >> 21) & 0x7F)
    ..addByte((size >> 14) & 0x7F)
    ..addByte((size >> 7) & 0x7F)
    ..addByte(size & 0x7F)
    ..add(bodyBytes);
  return out.toBytes();
}

Uint8List _buildMinimalFlacVorbis(List<String> comments) {
  final vc = BytesBuilder();
  void writeU32Le(int v) {
    final bd = ByteData(4)..setUint32(0, v, Endian.little);
    vc.add(bd.buffer.asUint8List());
  }

  final vendor = utf8.encode('SkiftTest');
  writeU32Le(vendor.length);
  vc.add(vendor);
  writeU32Le(comments.length);
  for (final c in comments) {
    final b = utf8.encode(c);
    writeU32Le(b.length);
    vc.add(b);
  }
  final vcBytes = vc.toBytes();
  final len = vcBytes.length;
  final out = BytesBuilder()
    ..add(ascii.encode('fLaC'))
    ..addByte(0x84) // last block + type 4 (VORBIS_COMMENT)
    ..addByte((len >> 16) & 0xFF)
    ..addByte((len >> 8) & 0xFF)
    ..addByte(len & 0xFF)
    ..add(vcBytes);
  return out.toBytes();
}

void main() {
  group('CrossfadeMath', () {
    test('equalPowerGains preserves constant power across transition', () {
      final start = CrossfadeMath.equalPowerGains(0.0);
      expect(start.outgoing, closeTo(1.0, 1e-6));
      expect(start.incoming, closeTo(0.0, 1e-6));

      final mid = CrossfadeMath.equalPowerGains(0.5);
      final power =
          (mid.outgoing * mid.outgoing) + (mid.incoming * mid.incoming);
      expect(power, closeTo(1.0, 1e-6));
      expect(mid.outgoing, closeTo(math.sqrt1_2, 1e-6));

      final end = CrossfadeMath.equalPowerGains(1.0);
      expect(end.outgoing, closeTo(0.0, 1e-6));
      expect(end.incoming, closeTo(1.0, 1e-6));
    });

    test('effectiveFadeDuration respects automix, short-track guard, and 25% cap',
        () {
      expect(
        CrossfadeMath.effectiveFadeDuration(
          crossfadeSeconds: 0,
          automixEnabled: false,
          trackDuration: const Duration(minutes: 3),
        ),
        Duration.zero,
      );
      expect(
        CrossfadeMath.effectiveFadeDuration(
          crossfadeSeconds: 0,
          automixEnabled: true,
          trackDuration: const Duration(minutes: 3),
        ),
        const Duration(milliseconds: 3500),
      );
      expect(
        CrossfadeMath.effectiveFadeDuration(
          crossfadeSeconds: 6,
          automixEnabled: false,
          trackDuration: const Duration(seconds: 10),
        ),
        Duration.zero,
      );
      expect(
        CrossfadeMath.effectiveFadeDuration(
          crossfadeSeconds: 10,
          automixEnabled: false,
          trackDuration: const Duration(seconds: 20),
        ),
        const Duration(seconds: 5),
      );
    });
  });

  group('ReplayGainMath & ReplayGainTagReader', () {
    test('computes Track/Album gain with prevent-clipping peak cap', () {
      const info = ReplayGainInfo(
        trackGainDb: 6.0,
        trackPeak: 0.95,
        albumGainDb: -3.0,
        albumPeak: 0.90,
      );
      // Without clipping limiter: +6 dB ≈ 1.995x
      final unlimited = ReplayGainMath.computeLinearMultiplier(
        info,
        ReplayGainMode.track,
        preventClipping: false,
      );
      expect(unlimited, closeTo(1.995, 0.01));

      // With clipping limiter & 0.95 peak: capped at 0.99 / 0.95 ≈ 1.042x
      final limited = ReplayGainMath.computeLinearMultiplier(
        info,
        ReplayGainMode.track,
        preventClipping: true,
      );
      expect(limited, closeTo(0.99 / 0.95, 0.01));

      // Album mode uses albumGainDb (-3.0 dB ≈ 0.708x)
      final album = ReplayGainMath.computeLinearMultiplier(
        info,
        ReplayGainMode.album,
      );
      expect(album, closeTo(0.708, 0.01));
    });

    test('normalizes YouTube loudnessDb offset when file tags absent', () {
      const ytHotTrack = ReplayGainInfo(loudnessDb: 6.0);
      final mult = ReplayGainMath.computeLinearMultiplier(
        ytHotTrack,
        ReplayGainMode.track,
      );
      // -6 dB ≈ 0.501x
      expect(mult, closeTo(0.501, 0.01));
    });

    test('parses ID3v2.3 TXXX ReplayGain tags cleanly', () {
      final bytes = _buildMinimalId3v23(const [
        ('REPLAYGAIN_TRACK_GAIN', '-7.25 dB'),
        ('REPLAYGAIN_TRACK_PEAK', '0.98765'),
        ('REPLAYGAIN_ALBUM_GAIN', '-6.10 dB'),
      ]);
      final info = ReplayGainTagReader.parseBytes(bytes);
      expect(info.trackGainDb, closeTo(-7.25, 1e-4));
      expect(info.trackPeak, closeTo(0.98765, 1e-5));
      expect(info.albumGainDb, closeTo(-6.10, 1e-4));
    });

    test('parses FLAC Vorbis Comment ReplayGain and Opus R128 tags', () {
      final flacBytes = _buildMinimalFlacVorbis(const [
        'TITLE=Demo',
        'REPLAYGAIN_TRACK_GAIN=-4.50 dB',
        'REPLAYGAIN_TRACK_PEAK=0.91',
      ]);
      final info = ReplayGainTagReader.parseBytes(flacBytes);
      expect(info.trackGainDb, closeTo(-4.50, 1e-4));
      expect(info.trackPeak, closeTo(0.91, 1e-4));

      // R128 Q7.8: -1280 / 256 = -5.0 dB + 5.0 dB ReplayGain ref shift = 0.0 dB
      expect(ReplayGainMath.parseR128Q78GainDb('-1280'), closeTo(0.0, 1e-4));
    });
  });

  group('Last.fm, ListenBrainz & Discord Rich Presence', () {
    test('LastFmSigner sorts keys, omits format/callback, and computes MD5', () {
      final sig = LastFmSigner.sign(
        const <String, String>{
          'method': 'auth.getMobileSession',
          'api_key': 'testkey',
          'username': 'alice',
          'format': 'json',
          'callback': 'cb',
        },
        'mysecret',
      );
      // Sorted string: "api_keytestkeymethodauth.getMobileSessionusernamealicemysecret"
      expect(sig, hasLength(32));
      expect(
        sig,
        LastFmSigner.sign(
          const <String, String>{
            'username': 'alice',
            'api_key': 'testkey',
            'method': 'auth.getMobileSession',
          },
          'mysecret',
        ),
      );
    });

    test('ScrobbleThreshold matches official 30s / 50% / 240s rules', () {
      expect(
        ScrobbleThreshold.isEligible(durationSec: 29, playedSec: 29),
        isFalse,
      );
      expect(
        ScrobbleThreshold.isEligible(durationSec: 30, playedSec: 15),
        isTrue,
      );
      expect(
        ScrobbleThreshold.isEligible(durationSec: 200, playedSec: 99),
        isFalse,
      );
      expect(
        ScrobbleThreshold.isEligible(durationSec: 200, playedSec: 100),
        isTrue,
      );
      expect(
        ScrobbleThreshold.isEligible(durationSec: 600, playedSec: 240),
        isTrue,
      );
    });

    test('DiscordPresencePayload builds Listening activity & clears when paused',
        () {
      const track = MediaTrack(
        id: 't1',
        provider: TrackProvider.ytmusic,
        title: 'Blinding Lights',
        artist: 'The Weeknd',
        album: 'After Hours',
        durationSec: 200,
      );
      final now = DateTime.utc(2026, 12, 13, 12, 0, 0);

      final playingPacket = DiscordPresencePayload.buildListeningPacket(
        track: track,
        isPlaying: true,
        position: const Duration(seconds: 40),
        duration: const Duration(seconds: 200),
        showTimestamps: true,
        showWhenPaused: false,
        nowUtc: now,
      );
      expect(playingPacket['op'], 3);
      final activities =
          (playingPacket['d'] as Map)['activities'] as List<dynamic>;
      expect(activities, hasLength(1));
      final act = activities.first as Map<String, dynamic>;
      expect(act['type'], 2);
      expect(act['details'], 'Blinding Lights');
      expect(act['state'], 'The Weeknd');
      final ts = act['timestamps'] as Map<String, int>;
      expect(ts['end']! - ts['start']!, 200000);

      final pausedCleared = DiscordPresencePayload.buildListeningPacket(
        track: track,
        isPlaying: false,
        position: const Duration(seconds: 40),
        duration: const Duration(seconds: 200),
        showTimestamps: true,
        showWhenPaused: false,
        nowUtc: now,
      );
      expect(
        ((pausedCleared['d'] as Map)['activities'] as List<dynamic>),
        isEmpty,
      );
    });

    test('DiscordWebAuthService.sanitizeCapturedToken validates user tokens',
        () {
      const sampleUserToken =
          'MTIzNDU2Nzg5MDEyMzQ1Njc4.GhIjKl.abcdefghijklmnopqrstuvwxyz0123456789';
      const sampleMfaToken =
          'mfa.abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

      expect(
        DiscordWebAuthService.sanitizeCapturedToken(sampleUserToken),
        sampleUserToken,
      );
      expect(
        DiscordWebAuthService.sanitizeCapturedToken('"$sampleUserToken"'),
        sampleUserToken,
      );
      expect(
        DiscordWebAuthService.sanitizeCapturedToken(r'"\"' '$sampleUserToken' r'\""'),
        sampleUserToken,
      );
      expect(
        DiscordWebAuthService.sanitizeCapturedToken(sampleMfaToken),
        sampleMfaToken,
      );

      expect(DiscordWebAuthService.sanitizeCapturedToken(null), isNull);
      expect(DiscordWebAuthService.sanitizeCapturedToken(''), isNull);
      expect(DiscordWebAuthService.sanitizeCapturedToken('"null"'), isNull);
      expect(DiscordWebAuthService.sanitizeCapturedToken('undefined'), isNull);
      expect(
        DiscordWebAuthService.sanitizeCapturedToken('Bearer $sampleUserToken'),
        isNull,
      );
      expect(
        DiscordWebAuthService.sanitizeCapturedToken('Bot $sampleUserToken'),
        isNull,
      );
      expect(
        DiscordWebAuthService.sanitizeCapturedToken('short.tok.val'),
        isNull,
      );
    });
  });
}
