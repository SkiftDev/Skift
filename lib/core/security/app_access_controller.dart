import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_models.dart';
import 'app_access_service.dart';

/// Reactive controller enforcing [AppAccessService] across startup, app resume,
/// periodic checks, and auth state transitions.
class AppAccessController extends StateNotifier<AppAccessState> {
  AppAccessController({
    required AppAccessService service,
    required AuthSession? Function() readSession,
    required bool enabled,
    AppAccessState? initialState,
    this.onAccessBlocked,
    Duration periodicInterval = const Duration(seconds: 20),
  })  : _service = service,
        _readSession = readSession,
        _enabled = enabled,
        _periodicInterval = periodicInterval,
        super(
          !enabled
              ? const AppAccessState.allowed()
              : (initialState ?? const AppAccessState.checking()),
        ) {
    if (_enabled) {
      if (state.isBlocked) {
        onAccessBlocked?.call();
      }
      _startPeriodicTimer();
      // Always verify live remote access policy in the background right after
      // Frame 1 (startup only checks local cache so cold boot never stalls).
      unawaited(refresh());
    }
  }

  final AppAccessService _service;
  final AuthSession? Function() _readSession;
  final bool _enabled;
  final Duration _periodicInterval;
  final void Function()? onAccessBlocked;

  Timer? _periodicTimer;
  Future<AppAccessState>? _inFlight;
  int _checkSeq = 0;

  void _startPeriodicTimer() {
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(_periodicInterval, (_) {
      unawaited(refresh());
    });
  }

  /// Pauses periodic foreground polling while the app is backgrounded.
  void onAppPaused() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  /// Re-evaluates remote access policy + sticky lock / 24h offline lease.
  Future<AppAccessState> refresh({
    bool showSpinner = false,
    bool forceNewRequest = false,
  }) async {
    if (!_enabled) return state;
    if (!forceNewRequest && _inFlight != null) {
      return _inFlight!;
    }
    final seq = ++_checkSeq;
    if (showSpinner && mounted && !state.isRefreshing) {
      state = state.copyWith(isRefreshing: true);
    }

    final future = _runCheck(seq);
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    }
  }

  Future<AppAccessState> _runCheck(int seq) async {
    final next = await _service.verifyAccess(session: _readSession());
    if (!mounted || seq != _checkSeq) return state;
    final wasBlocked = state.isBlocked;
    state = next;
    if (next.isBlocked && !wasBlocked) {
      onAccessBlocked?.call();
    } else if (next.isBlocked) {
      onAccessBlocked?.call();
    }
    return next;
  }

  /// Called when the app returns to foreground — restarts live polling and
  /// checks Supabase immediately so locks apply without waiting.
  Future<void> onAppResumed() async {
    if (!_enabled) return;
    _startPeriodicTimer();
    await refresh(forceNewRequest: true);
  }

  /// Called whenever the active auth session changes (e.g., user signs in
  /// when guest mode is disabled, or signs out).
  Future<void> onAuthSessionChanged() async {
    if (!_enabled) return;
    await refresh(forceNewRequest: true);
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    super.dispose();
  }
}
