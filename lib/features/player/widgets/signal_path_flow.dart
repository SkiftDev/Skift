import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

const _cycleUs = 4000000;
const _activeUs = 2200000;

// Painters and notification windows must use the same transfer timings.
const signalSourceEnd = 0.33;
const signalEndpointStart = 0.73;
const signalIncomingSpan = 0.068;
const signalOutgoingSpan = 0.072;
const signalTailSpan = 0.04;

double signalStageHitTime(int stageIndex) => 0.29 + stageIndex * 0.14;

/// Fraction of each loop cycle spent actively transferring a pulse from
/// `SOURCE` to `HARDWARE ENDPOINT` (~2.2s active transfer + ~1.8s calm delay).
const double kSignalTransferActiveFraction = _activeUs / _cycleUs;

/// Maps `[0.0, 1.0)` controller time into active transfer progress
/// `[0.0, 1.0)` during [kSignalTransferActiveFraction], or `null` during the
/// quiet resting delay between pulses.
double? signalTransferProgress(double flowProgress) {
  if (flowProgress < 0.0 || flowProgress >= kSignalTransferActiveFraction) {
    return null;
  }
  return (flowProgress / kSignalTransferActiveFraction).clamp(0.0, 1.0);
}

/// Computes `[0.0, 1.0]` glow activation for stage [stageIndex] (`0..3`) when
/// the downward bus pulse hits its icon node along the active transfer window.
double calculateSignalNodeActivation({
  required double flowProgress,
  required int stageIndex,
  required bool animate,
}) {
  if (!animate) return 0.0;
  final double? transferT = signalTransferProgress(flowProgress);
  if (transferT == null) return 0.0;

  final hitT = signalStageHitTime(stageIndex);
  final double delta = transferT - hitT;

  if (delta >= -0.045 && delta < 0.0) {
    final double lead = (delta + 0.045) / 0.045;
    return lead * lead;
  }
  if (delta >= 0.0 && delta <= 0.10) {
    final double decay = 1.0 - (delta / 0.10);
    return math.pow(decay, 1.5).toDouble();
  }
  return 0.0;
}

/// One pulse clock per sheet. Node, rail and border listeners receive updates
/// only during their part of the transfer, plus one update to clear the pulse.
class SignalPathFlow {
  SignalPathFlow(TickerProvider vsync) {
    _ticker = vsync.createTicker(_onFrame);
  }

  late final Ticker _ticker;
  Timer? _wake;
  Duration? _origin;
  bool _enabled = false;

  static const _idle = kSignalTransferActiveFraction;
  final _source = ValueNotifier(_idle);
  final _endpoint = ValueNotifier(_idle);
  final _rails = List.generate(4, (_) => ValueNotifier(_idle));
  final _hits = List.generate(4, (_) => ValueNotifier(0.0));

  ValueListenable<double> border({required bool source}) =>
      source ? _source : _endpoint;
  ValueListenable<double> rail(int stage) => _rails[stage];
  ValueListenable<double> hit(int stage) => _hits[stage];

  void setEnabled(bool enabled) {
    // Telemetry can rebuild the sheet while the wake timer is pending.
    if (_enabled == enabled) return;
    _enabled = enabled;
    if (enabled) {
      _ticker.start();
    } else {
      _wake?.cancel();
      _wake = null;
      _ticker.stop();
      _origin = null;
      _publish(_idle);
    }
  }

  void _onFrame(Duration elapsed) {
    // Keep the original vsync epoch across sleeps. A late frame or timer
    // must not push back all subsequent four-second boundaries.
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    final origin = _origin ??= now - elapsed;
    final phaseUs = (now - origin).inMicroseconds % _cycleUs;
    if (phaseUs < _activeUs) {
      _publish(phaseUs / _cycleUs);
      return;
    }

    _ticker.stop();
    _wake = Timer(Duration(microseconds: _cycleUs - phaseUs), () {
      _wake = null;
      if (_enabled) _ticker.start();
    });
    _publish(_idle);
  }

  void _publish(double phase) {
    final t = signalTransferProgress(phase);
    _source.value = t != null && t <= signalSourceEnd ? phase : _idle;
    _endpoint.value = t != null && t >= signalEndpointStart ? phase : _idle;
    for (var stage = 0; stage < _rails.length; stage++) {
      final hitTime = signalStageHitTime(stage);
      // Include the incoming segment and the outgoing tail after the hit.
      final active = t != null &&
          t >= hitTime - signalIncomingSpan &&
          t <= hitTime + signalOutgoingSpan + signalTailSpan;
      _rails[stage].value = active ? phase : _idle;
      _hits[stage].value = active
          ? calculateSignalNodeActivation(
              flowProgress: phase,
              stageIndex: stage,
              animate: true,
            )
          : 0.0;
    }
  }

  void dispose() {
    _enabled = false;
    _wake?.cancel();
    _ticker.dispose();
    _source.dispose();
    _endpoint.dispose();
    for (final rail in _rails) {
      rail.dispose();
    }
    for (final hit in _hits) {
      hit.dispose();
    }
  }
}
