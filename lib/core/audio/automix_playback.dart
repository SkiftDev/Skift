part of 'skift_audio_controller.dart';

/// One preparation at a time per controller. Superseded jobs cannot change
/// either player. Keep only the measurements, never the PCM windows.
class _MixAnalysis {
  Object? _identity;
  (MixWindow, MixWindow)? _windows;
  bool _reading = false;
  int _retryAt = 0;

  void reset() {
    _identity = null;
    _windows = null;
    _retryAt = 0;
  }

  String? _path(AudioSource? source) {
    if (source is! UriAudioSource) return null;
    final uri = source.uri;
    if (uri.scheme == 'content') return uri.toString();
    if (uri.scheme == 'file') return uri.toFilePath();
    return null;
  }

  MixPlan? plan(
    SkiftAudioController controller,
    _PreparedStandbyTrack standby,
    int remainingMs,
  ) {
    final active = controller._player;
    final source = active.audioSource;
    final incoming = controller._standbyPlayer?.audioSource;
    final duration = controller._playback.duration.inMilliseconds;
    final next = standby.duration?.inMilliseconds ?? 0;
    if (duration < 12000 ||
        next < 12000 ||
        kIsWeb ||
        controller._playback.currentTrack?.isCueTrack == true ||
        incoming is! UriAudioSource) {
      return null;
    }
    final key = (source, incoming, standby, duration);
    if (_identity != key) {
      if (_reading || remainingMs < 14000) return null;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now < _retryAt) return null;
      final head = _path(incoming);
      final cacheKey = controller._activeCacheKey;
      final tail = _path(source) ??
          (cacheKey == null
              ? null
              : controller._audioCache.getCachedEntry(cacheKey)?.filePath);
      if (head == null || tail == null) {
        _retryAt = now + 3000;
        return null;
      }
      _identity = key;
      _windows = null;
      _reading = true;
      unawaited(_measure(controller, key, tail, head, duration, next));
    }
    final pair = _windows;
    if (pair == null ||
        remainingMs > 14000 ||
        active.speed != 1 ||
        active.pitch != 1) {
      return null;
    }
    return MixPlan.build(
      outro: pair.$1,
      intro: pair.$2,
      durationMs: duration,
      nextMs: next,
      manualSeconds: controller.crossfadeSeconds,
      style: controller.readAutomixStyle?.call() ?? AutomixStyle.adaptive,
    );
  }

  Future<void> _measure(
    SkiftAudioController controller,
    (AudioSource?, AudioSource?, _PreparedStandbyTrack, int) key,
    String tail,
    String head,
    int duration,
    int next,
  ) async {
    bool valid() =>
        _identity == key &&
        controller.isAutomixEnabled &&
        !controller._bitPerfectEnabled &&
        controller._player.audioSource == key.$1;
    try {
      final outro = await controller.readWindow(
        (
          path: tail,
          startMs: math.max(0, duration - 16000),
          lengthMs: math.min(duration, 16000),
          outro: true,
        ),
      );
      if (!valid() || outro == null) return;
      final intro = await controller.readWindow(
        (
          path: head,
          startMs: 0,
          lengthMs: math.min(next, 16000),
          outro: false,
        ),
      );
      if (valid() && intro != null) _windows = (outro, intro);
    } catch (_) {
      // Unsupported decoder, unseekable document or evicted cache entry.
    } finally {
      _reading = false;
    }
  }
}

/// Temporary beat matching never writes to the user's Sound Lab preset.
class _MixControls {
  _MixControls(this.outgoing, this.incoming, this.plan);

  final AudioPlayer outgoing;
  final AudioPlayer incoming;
  final MixPlan plan;
  bool _ownsRate = false;
  double _lastRate = 1;
  bool get _bass => plan.bassSwap && !kIsWeb && Platform.isAndroid;

  static const _dsp = MethodChannel(SkiftSoundLabDsp.channelName);
  void _cut(AudioPlayer deck, double amount) {
    unawaited(
      _dsp.invokeMethod<void>('mixBass', {
        'player': deck.skiftPlayerId,
        'cut': amount,
      }).catchError((_) {}),
    );
  }

  void start() {
    if ((plan.speedRatio - 1).abs() > .001 && incoming.speed == 1) {
      _lastRate = plan.speedRatio;
      _ownsRate = true;
      unawaited(incoming.setSpeed(_lastRate).catchError((_) {}));
    }
    if (_bass) _cut(incoming, .72);
  }

  void update(double progress) {
    if (_bass) {
      _cut(outgoing, .72 * ((progress - .25) / .28).clamp(0.0, 1.0));
      _cut(incoming, .72 * ((.75 - progress) / .28).clamp(0.0, 1.0));
    }
    if (!_ownsRate || progress < .72) return;
    if ((incoming.speed - _lastRate).abs() > .0001) {
      _ownsRate = false;
      return;
    }
    final target = 1 + (plan.speedRatio - 1) * (1 - progress) / .28;
    if ((target - _lastRate).abs() < .002) return;
    _lastRate = target;
    unawaited(incoming.setSpeed(target).catchError((_) {}));
  }

  void restore() {
    if (_bass) {
      _cut(outgoing, 0);
      _cut(incoming, 0);
    }
    if (_ownsRate && (incoming.speed - _lastRate).abs() < .0001) {
      unawaited(incoming.setSpeed(1).catchError((_) {}));
    }
    _ownsRate = false;
  }
}
