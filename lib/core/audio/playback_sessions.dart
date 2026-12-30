part of 'skift_audio_controller.dart';

/// Manages the active listening slot, including the unnamed "Last queue".
/// No audio, stream resolution or autoplay is triggered by opening a slot.
class PlaybackSessions {
  PlaybackSessions._(this._audio);

  final SkiftAudioController _audio;
  SessionStore? _store;
  String? _owner;
  String _active = SessionStore.automatic;
  int _epoch = 0;
  bool _switching = false;
  bool _scheduled = false;
  bool _dirty = true;
  bool _private = false;
  bool _privateQueue = false;

  void setPrivate(bool enabled) {
    if (enabled && !_private) {
      unawaited(flush());
      _privateQueue = true;
      _soundTimer?.cancel();
    }
    _private = enabled;
  }
  Duration _lastPosition = Duration.zero;
  Timer? _soundTimer;
  Future<void> _ready = Future.value();

  Future<void> get ready => _ready;
  bool get savesPaused => _private || _privateQueue;
  String get active => _active;
  Map<String, String> get names => _store?.names ?? const {};
  PlaybackSession? read(String id) => _store?.read(id);
  bool get canSave =>
      _store != null &&
      !savesPaused &&
      !_switching &&
      _audio._playback.currentTrack != null &&
      PlaybackSession.isMusic(_audio._playback.currentTrack!);

  Future<void> attach(String owner) {
    if (_owner == owner) return _ready;
    final switchingAccount = _owner != null;
    _owner = owner;
    _privateQueue = false;
    _store = null;
    _active = SessionStore.automatic;
    _switching = false;
    _soundTimer?.cancel();
    return _ready = _open(owner, ++_epoch, switchingAccount);
  }

  bool _valid(int epoch) => _audio._alive && epoch == _epoch;

  Future<void> _open(String owner, int epoch, bool switchingAccount) async {
    if (switchingAccount) {
      await _audio._clearSessionPlayer();
      if (!_valid(epoch)) return;
    }
    final sequence = _audio._playRequestSeq;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_valid(epoch)) return;
      final store = SessionStore(prefs, owner);
      final id = store.active;
      final saved = store.read(id);
      final session = await saved?.available();
      if (session != null) await _audio.sessionSoundReady;
      if (!_valid(epoch)) return;
      _store = store;
      if (_audio._playRequestSeq != sequence ||
          (!switchingAccount && _audio._playRequestSeq > 0)) {
        _changed();
        return;
      }
      if (session != null) {
        _active = id;
        _switching = true;
        _audio._installSession(session);
        _lastPosition = session.position;
        _dirty = !identical(saved, session);
      } else if (saved == null &&
          !switchingAccount &&
          _audio.currentTrackId == null &&
          (prefs.getString('skift_local_data_owner_user_id_v1') ?? '') ==
              owner) {
        await _audio._hydrateLastPlayedTrack();
      }
    } catch (error) {
      debugPrint('Playback session restore failed: $error');
    } finally {
      if (_valid(epoch)) _switching = false;
    }
  }

  void _changed() {
    if (!canSave) return;
    _dirty = true;
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      if (_audio._alive) unawaited(flush());
    });
  }

  void soundChanged() {
    if (!canSave) return;
    _dirty = true;
    _soundTimer?.cancel();
    _soundTimer = Timer(const Duration(milliseconds: 500), _changed);
  }

  void _progress(Duration position) {
    if (canSave &&
        (position - _lastPosition).abs() >= const Duration(seconds: 10)) {
      unawaited(flush());
    }
  }

  void _newQueue() {
    if (_active != SessionStore.automatic) unawaited(flush());
    _privateQueue = _private;
    _active = SessionStore.automatic;
    _dirty = true;
  }

  PlaybackSession _capture() {
    final state = _audio._playback;
    final current = state.currentTrack!;
    final found = state.queueIndex >= 0 &&
        state.queueIndex < state.queue.length &&
        state.queue[state.queueIndex].id == current.id;
    final queue = found ? state.queue : [current, ...state.queue];
    return PlaybackSession(
      queue: queue,
      index: found ? state.queueIndex : 0,
      original: _audio._originalQueue,
      position: _audio._pendingPosition ?? _audio.positionListenable.value,
      shuffled: state.isShuffled,
      repeat: state.repeatMode,
      streamVersion: _audio._streamVersion,
      fixedQueueId: state.fixedQueueId,
      sound: _audio.captureSessionSound?.call() ?? const {},
    );
  }

  /// Explicit operations propagate storage failures to the UI. Autosave
  /// failures are retried on the next checkpoint without stopping playback.
  Future<void> flush({bool reportFailure = false}) async {
    final store = _store;
    if (store == null || !canSave) return;
    final id = _active;
    final full = _dirty || store.active != id;
    try {
      final snapshot = _capture();
      _dirty = false;
      _lastPosition = snapshot.position;
      await store.commit(() async {
        await store.write(id, snapshot, full: full);
        if (store.active != id) await store.select(id);
      });
    } catch (error) {
      _dirty = true;
      if (reportFailure) rethrow;
      debugPrint('Playback session checkpoint failed: $error');
    }
  }

  String _name(String input, [String? except]) {
    final name = input.trim();
    if (name.isEmpty) throw ArgumentError('Enter a session name.');
    if (names.entries.any(
      (e) => e.key != except && e.value.toLowerCase() == name.toLowerCase(),
    )) {
      throw ArgumentError('That name is already in use.');
    }
    return name;
  }

  Future<void> saveAs(String input) async {
    final name = _name(input);
    if (!canSave) throw StateError('Play a song before saving a session.');
    final store = _store!;
    final epoch = _epoch;
    await flush(reportFailure: true);
    if (!_valid(epoch) || !canSave) return;
    final snapshot = _capture();
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    await store.commit(() async {
      await store.write(id, snapshot, full: true);
      await store.rename(id, name);
      await store.select(id);
    });
    if (_valid(epoch)) {
      _active = id;
      _dirty = true;
    }
  }

  Future<void> rename(String id, String input) async {
    final store = _store!;
    final name = _name(input, id);
    if (id == SessionStore.automatic || !names.containsKey(id)) return;
    await store.commit(() => store.rename(id, name));
  }

  Future<void> delete(String id) async {
    final store = _store!;
    if (id == SessionStore.automatic || !names.containsKey(id)) return;
    if (_active == id) {
      _active = SessionStore.automatic;
      _dirty = true;
      await flush(reportFailure: true);
    }
    await store.commit(() async {
      if (store.active == id) await store.select(SessionStore.automatic);
      await store.remove(id);
    });
  }

  Future<void> switchTo(String id) async {
    final store = _store!;
    if (_switching || (id == _active && canSave)) return;
    var epoch = _epoch;
    final snapshot = await store.read(id)?.available();
    if (snapshot == null) {
      throw StateError('No playable files remain in this session.');
    }
    await _audio.sessionSoundReady;
    if (!_valid(epoch)) return;
    await flush(reportFailure: true);
    if (!_valid(epoch)) return;
    epoch = ++_epoch;
    _switching = true;
    try {
      await _audio._clearSessionPlayer(clearTrack: false);
      if (!_valid(epoch)) return;
      _active = id;
      _privateQueue = _private;
      _audio._installSession(snapshot);
      _lastPosition = snapshot.position;
      _dirty = true;
      await store.commit(() => store.select(id));
    } finally {
      if (_valid(epoch)) _switching = false;
    }
  }

  void _dispose() {
    unawaited(flush());
    _epoch++;
    _soundTimer?.cancel();
  }
}
