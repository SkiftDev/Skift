import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'skift_sound_lab_dsp.dart';

typedef LabMeter = ({double reduction, bool overload});

/// Linear magnitudes from the same native window. PCM is measured at
/// conversion, before platform mixing, Bluetooth or device gain.
typedef TuningLevels = ({
  double input,
  double pcm,
  double truePeak,
  bool clipped,
  bool limiting,
  double reduction,
});

typedef BluetoothVolume = ({int port, bool independent});
typedef LabReadout = ({
  int rate,
  int processingRate,
  String input,
  String output,
  bool preview,
  bool bypass,
  String tier,
  double preamp,
});

/// One request at a time. The token changes on active native plan changes,
/// including intermediate fades and dynamic boost attenuation.
class SoundLabTelemetry {
  SoundLabTelemetry({
    this.channel = const MethodChannel(SkiftSoundLabDsp.channelName),
  });
  final MethodChannel channel;
  final curve = ValueNotifier<Float64List?>(null);
  final spectrum = ValueNotifier<Float64List?>(null);
  bool showSpectrum = true;
  final meter = ValueNotifier<LabMeter>((reduction: 0.0, overload: false));
  // Measured after limiting, before the final PCM safety stage.
  final overFullScale = ValueNotifier<bool>(false);
  final tuningLevels = ValueNotifier<TuningLevels?>(null);
  final readout = ValueNotifier<LabReadout?>(null);
  final bluetooth = ValueNotifier<BluetoothVolume?>(null);
  bool? dvcActive;
  double masterDb = 0.0;
  double volumeBoost = 1.0;
  Timer? _timer;
  int _epoch = 0;
  String? _token;
  bool _busy = false;
  bool get running => _timer != null;

  Future<bool> setIndependentVolume(int port, bool enabled) async {
    if (bluetooth.value?.port != port) return false;
    try {
      return await channel.invokeMethod<bool>('setIndependentVolume', {
            'port': port,
            'enabled': enabled,
          }) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  void setActive(bool active) {
    if (active == running) return;
    _epoch++;
    _timer?.cancel();
    _timer = null;
    if (!active) {
      tuningLevels.value = null;
      return;
    }
    _token = null;
    _timer = Timer.periodic(const Duration(milliseconds: 32), (_) => _poll());
    unawaited(_poll());
  }

  Future<void> _poll() async {
    if (_busy || !running) return;
    _busy = true;
    final epoch = _epoch;
    try {
      final data = await channel.invokeMapMethod<String, dynamic>(
        'getLabFrame',
        {'token': _token, 'spectrum': showSpectrum},
      );
      if (epoch != _epoch) return;
      if (data == null) {
        tuningLevels.value = null;
        return;
      }
      final port = data['bluetoothPort'];
      bluetooth.value = port is int && port > 0
          ? (port: port, independent: data['independentVolume'] == true)
          : null;
      spectrum.value = showSpectrum ? data['spectrum'] as Float64List? : null;
      overFullScale.value = data['overFullScale'] == true;
      if (data.containsKey('dvcActive')) {
        dvcActive = data['dvcActive'] == true;
      }
      if (data['masterDb'] is num) {
        final v = (data['masterDb'] as num).toDouble();
        if (v.isFinite) masterDb = v;
      }
      if (data['volumeBoost'] is num) {
        final v = (data['volumeBoost'] as num).toDouble();
        if (v.isFinite) volumeBoost = v.clamp(1.0, 2.0);
      }
      meter.value = (
        reduction: (data['gr'] as num?)?.toDouble() ?? 0.0,
        overload: data['overload'] == true
      );
      final input = data['preLimiterPeak'];
      final pcm = data['pcmPeak'];
      final truePeak = data['pcmTruePeak'];
      final clipped = data['pcmClipped'];
      tuningLevels.value = data['preview'] == false &&
              data['bypass'] != true &&
              input is num &&
              input.isFinite &&
              input >= 0 &&
              pcm is num &&
              pcm.isFinite &&
              pcm >= 0 &&
              truePeak is num &&
              truePeak.isFinite &&
              truePeak >= 0 &&
              clipped is bool
          ? (
              input: input.toDouble(),
              pcm: pcm.toDouble(),
              truePeak: truePeak.toDouble(),
              clipped: clipped,
              limiting: meter.value.overload || meter.value.reduction >= 0.05,
              reduction: meter.value.reduction,
            )
          : null;
      final response = data['response'];
      if (response is Float64List && response.length == 1029) {
        _token = data['token'] as String?;
        curve.value = response;
      }
      final samples = curve.value;
      if (samples == null) return;
      readout.value = (
        rate: samples[1024].round(),
        processingRate: samples[1025].round(),
        input: data['input'] as String? ?? '',
        output: data['output'] as String? ?? '',
        preview: data['preview'] == true,
        bypass: data['bypass'] == true,
        tier: data['tier'] as String? ?? 'Global',
        preamp: samples[1026],
      );
    } on MissingPluginException {
      if (epoch == _epoch) setActive(false);
    } on PlatformException {
      if (epoch == _epoch) tuningLevels.value = null;
      // A format change may race a poll. Retry on the next visible frame.
    } finally {
      _busy = false;
    }
  }

  void dispose() {
    setActive(false);
    curve.dispose();
    spectrum.dispose();
    meter.dispose();
    overFullScale.dispose();
    tuningLevels.dispose();
    readout.dispose();
    bluetooth.dispose();
  }
}

class SoundLabSession extends StatefulWidget {
  const SoundLabSession({
    required this.enabled,
    required this.child,
    this.channel,
    super.key,
  });
  final bool enabled;
  final Widget child;
  final MethodChannel? channel;
  static SoundLabTelemetry of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LabScope>()!.telemetry;

  @override
  State<SoundLabSession> createState() => _SessionState();
}

class _SessionState extends State<SoundLabSession> with WidgetsBindingObserver {
  late final SoundLabTelemetry telemetry = widget.channel == null
      ? SoundLabTelemetry()
      : SoundLabTelemetry(channel: widget.channel!);
  bool visible = false;
  bool resumed =
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _sync() => telemetry.setActive(widget.enabled && visible && resumed);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    visible = TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _sync();
  }

  @override
  void didUpdateWidget(SoundLabSession oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    telemetry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _LabScope(telemetry: telemetry, child: widget.child);
}

class _LabScope extends InheritedWidget {
  const _LabScope({required this.telemetry, required super.child});
  final SoundLabTelemetry telemetry;
  @override
  bool updateShouldNotify(_LabScope oldWidget) =>
      telemetry != oldWidget.telemetry;
}
