// Run only with -Pphase2Probe -Ptarget=test/phase4_device_probe.dart.
// The player is muted downstream of the Media3 DSP sink.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/skift_sound_lab_dsp.dart';
import 'package:skift_app/core/audio/sound_lab_presets.dart';
import 'package:skift_app/core/audio/sound_lab_telemetry.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/features/deck/widgets/skift_eq_widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final fx = AudioFxState(
    eqMode: EqMode.parametric,
    preampDb: -6,
    parametricBands: const [
      ParametricEqBand(id: 'probe', freqHz: 1000, gainDb: 3, q: 1),
    ],
  );
  var started = false;
  runApp(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: SoundLabSession(
              enabled: true,
              child: Builder(
                builder: (context) {
                  final lab = SoundLabSession.of(context);
                  if (!started) {
                    started = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      unawaited(probe(lab, fx));
                    });
                  }
                  return SkiftCompositeResponseCard(
                    fx: fx,
                    accent: Colors.teal,
                    onTap: () {},
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> probe(SoundLabTelemetry lab, AudioFxState fx) async {
  final player = AudioPlayer();
  final dsp = SkiftSoundLabDsp();
  final file = File('${Directory.systemTemp.path}/lab-test.wav');
  try {
    const rate = 48000, frames = rate * 18;
    final wav = ByteData(44 + frames * 4);
    void tag(int i, String s) =>
        wav.buffer.asUint8List().setAll(i, s.codeUnits);
    void u32(int i, int n) => wav.setUint32(i, n, Endian.little);
    void u16(int i, int n) => wav.setUint16(i, n, Endian.little);
    tag(0, 'RIFF');
    u32(4, 36 + frames * 4);
    tag(8, 'WAVEfmt ');
    u32(16, 16);
    u16(20, 1);
    u16(22, 2);
    u32(24, rate);
    u32(28, rate * 4);
    u16(32, 4);
    u16(34, 16);
    tag(36, 'data');
    u32(40, frames * 4);
    for (var i = 0; i < frames; i++) {
      final sample = (22000 * math.sin(2 * math.pi * i / 48)).round();
      u16(44 + 4 * i, sample);
      u16(46 + 4 * i, sample);
    }
    await file.writeAsBytes(wav.buffer.asUint8List());
    await player.setVolume(0);
    await dsp.updateParams(fx, isLiveTrack: false);
    await player.setFilePath(file.path);
    unawaited(player.play());
    for (final border in [false, true]) {
      final value = border ? 12.0 : -6.0;
      if (border) {
        await SoundLabPresets.send(
          'stageEdit',
          SkiftSoundLabDsp.serializeParams(
            fx.copyWith(preampDb: value),
            isLiveTrack: false,
            dspBorderGain: true,
          ),
        );
      }
      final ok = await dsp.updateParams(
        fx.copyWith(preampDb: value),
        isLiveTrack: false,
        dspBorderGain: border,
      );
      var pass = false;
      for (var i = 0; i < 60; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final data = lab.curve.value;
        final status = lab.readout.value;
        final gr = lab.meter.value;
        if (data == null || status == null) continue;
        pass = ok &&
            lab.spectrum.value?.length == 48 &&
            (!border || status.tier == 'Manual') &&
            !status.preview &&
            !status.bypass &&
            status.rate == rate &&
            status.processingRate == rate &&
            data.take(1024).every((v) => v.isFinite) &&
            (data[801] - data[289]).abs() < 1e-7 &&
            (!border || (gr.reduction > 5 && gr.overload));
        if (pass || i % 10 == 0) {
          debugPrint(
            'PHASE4 pass=$pass border=$border status=$status samples=${data.length} fft=${lab.spectrum.value?.length} near1k=${data[289]} meter=$gr pos=${player.position.inMilliseconds}',
          );
        }
        if (pass) break;
      }
      if (!pass) throw StateError('Invalid frame, border=$border');
    }
    debugPrint('PHASE4 PASS');
  } catch (error, stack) {
    debugPrint('PHASE4 FAIL $error $stack');
  } finally {
    await SoundLabPresets.send('resume');
    await player.dispose();
    if (await file.exists()) await file.delete();
  }
}
