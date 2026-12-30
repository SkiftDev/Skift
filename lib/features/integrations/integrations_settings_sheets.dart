import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/integrations/discord_app_presence.dart';
import '../../core/integrations/discord_rpc_service.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/skift_luxury_switch.dart';
import '../../shared/widgets/minx_m3e_kit.dart';

/// Modal bottom sheets for configuring Last.fm, ListenBrainz, Discord Rich
/// Presence, and Android Home-Screen Widgets inside App Settings.
class LastFmSetupSheet extends ConsumerStatefulWidget {
  const LastFmSetupSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const LastFmSetupSheet(),
    );
  }

  @override
  ConsumerState<LastFmSetupSheet> createState() => _LastFmSetupSheetState();
}

class _LastFmSetupSheetState extends ConsumerState<LastFmSetupSheet> {
  final _apiKeyCtrl = TextEditingController();
  final _apiSecretCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _apiSecretCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ref.read(integrationsProvider.notifier).connectLastFm(
          apiKey: _apiKeyCtrl.text,
          apiSecret: _apiSecretCtrl.text,
          username: _userCtrl.text,
          password: _passCtrl.text,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = res.ok ? null : res.error;
    });
    if (res.ok) {
      _passCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final state = ref.watch(integrationsProvider);
    final ctrl = ref.read(integrationsProvider.notifier);

    return _IntegrationModalShell(
      title: 'Last.fm Scrobbling',
      subtitle: 'Scrobble plays after 50% or 4 minutes, with offline retry queue.',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.lastFmConnected) ...[
            _StatusCard(
              leadingIcon: Icons.radio_rounded,
              title: state.lastFmUsername.isNotEmpty
                  ? 'Connected as ${state.lastFmUsername}'
                  : 'Connected to Last.fm',
              subtitle:
                  '${state.lastFmScrobbleCount} scrobbles sent · ${state.pendingScrobbleCount} queued',
              accent: tokens.accent,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enable Scrobbling',
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Send Now Playing & completed tracks to Last.fm',
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                SkiftLuxurySwitch(
                  value: state.lastFmEnabled,
                  onChanged: ctrl.setLastFmEnabled,
                ),
              ],
            ),
            if (state.pendingScrobbleCount > 0) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => ctrl.flushPendingScrobbles(),
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: Text('Retry ${state.pendingScrobbleCount} queued scrobbles'),
              ),
            ],
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => ctrl.disconnectLastFm(),
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.danger,
                side: BorderSide(color: tokens.danger.withValues(alpha: 0.45)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('Disconnect Last.fm'),
            ),
          ] else ...[
            _StyledField(
              controller: _apiKeyCtrl,
              label: 'Last.fm API Key',
              hint: 'From last.fm/api/account/create',
            ),
            const SizedBox(height: 10),
            _StyledField(
              controller: _apiSecretCtrl,
              label: 'Last.fm API Secret',
              hint: 'Shared secret from your Last.fm API app',
              obscure: true,
            ),
            const SizedBox(height: 10),
            _StyledField(
              controller: _userCtrl,
              label: 'Username',
              hint: 'Your Last.fm username',
            ),
            const SizedBox(height: 10),
            _StyledField(
              controller: _passCtrl,
              label: 'Password',
              hint: 'Used once to mint a session key (never saved)',
              obscure: true,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: context.text.bodySmall?.copyWith(color: tokens.danger),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: _busy ? null : _connect,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.accent,
                  foregroundColor: tokens.onAccent,
                  disabledBackgroundColor: tokens.accent,
                  disabledForegroundColor: tokens.onAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tokens.onAccent,
                        ),
                      )
                    : const Text(
                        'Connect Last.fm',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ListenBrainzSetupSheet extends ConsumerStatefulWidget {
  const ListenBrainzSetupSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ListenBrainzSetupSheet(),
    );
  }

  @override
  ConsumerState<ListenBrainzSetupSheet> createState() =>
      _ListenBrainzSetupSheetState();
}

class _ListenBrainzSetupSheetState
    extends ConsumerState<ListenBrainzSetupSheet> {
  final _tokenCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ref
        .read(integrationsProvider.notifier)
        .connectListenBrainz(_tokenCtrl.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = res.ok ? null : res.error;
    });
    if (res.ok) _tokenCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final state = ref.watch(integrationsProvider);
    final ctrl = ref.read(integrationsProvider.notifier);

    return _IntegrationModalShell(
      title: 'ListenBrainz Scrobbling',
      subtitle: 'Open-source listening history synced via your User Token.',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.listenBrainzConnected) ...[
            _StatusCard(
              leadingIcon: Icons.graphic_eq_rounded,
              title: state.listenBrainzUsername.isNotEmpty
                  ? 'Connected as ${state.listenBrainzUsername}'
                  : 'Connected to ListenBrainz',
              subtitle:
                  '${state.listenBrainzScrobbleCount} listens submitted · ${state.pendingScrobbleCount} queued',
              accent: tokens.accent,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enable ListenBrainz',
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Submit Playing Now & completed listens automatically',
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                SkiftLuxurySwitch(
                  value: state.listenBrainzEnabled,
                  onChanged: ctrl.setListenBrainzEnabled,
                ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => ctrl.disconnectListenBrainz(),
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.danger,
                side: BorderSide(color: tokens.danger.withValues(alpha: 0.45)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('Disconnect ListenBrainz'),
            ),
          ] else ...[
            _StyledField(
              controller: _tokenCtrl,
              label: 'ListenBrainz User Token',
              hint: 'Find it at listenbrainz.org/settings',
              obscure: true,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: context.text.bodySmall?.copyWith(color: tokens.danger),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: _busy ? null : _connect,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.accent,
                  foregroundColor: tokens.onAccent,
                  disabledBackgroundColor: tokens.accent,
                  disabledForegroundColor: tokens.onAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tokens.onAccent,
                        ),
                      )
                    : const Text(
                        'Validate & Connect',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

const String _kDiscordClydeGlyphSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">'
    '<path fill="#FFFFFF" d="M20.317 4.37a19.791 19.791 0 0 0-4.885-1.515.074.074 0 0 0-.079.037c-.21.375-.444.864-.608 1.25a18.27 18.27 0 0 0-5.487 0 12.64 12.64 0 0 0-.617-1.25.077.077 0 0 0-.079-.037A19.736 19.736 0 0 0 3.677 4.37a.07.07 0 0 0-.032.027C.533 9.046-.32 13.58.099 18.057a.082.082 0 0 0 .031.057 19.9 19.9 0 0 0 5.993 3.03.078.078 0 0 0 .084-.028c.462-.63.874-1.295 1.226-1.994a.076.076 0 0 0-.041-.106 13.107 13.107 0 0 1-1.872-.892.077.077 0 0 1-.008-.128 10.2 10.2 0 0 0 .372-.292.074.074 0 0 1 .077-.01c3.928 1.793 8.18 1.793 12.062 0a.074.074 0 0 1 .078.01c.12.098.246.198.373.292a.077.077 0 0 1-.006.127 12.299 12.299 0 0 1-1.873.892.077.077 0 0 0-.041.107c.36.698.772 1.362 1.225 1.993a.076.076 0 0 0 .084.028 19.839 19.839 0 0 0 6.002-3.03.077.077 0 0 0 .032-.054c.5-5.177-.838-9.674-3.549-13.66a.061.061 0 0 0-.031-.028zM8.02 15.33c-1.183 0-2.157-1.085-2.157-2.419 0-1.333.956-2.419 2.157-2.419 1.21 0 2.176 1.096 2.157 2.42 0 1.333-.956 2.418-2.157 2.418zm7.975 0c-1.183 0-2.157-1.085-2.157-2.419 0-1.333.955-2.419 2.157-2.419 1.21 0 2.176 1.096 2.157 2.42 0 1.333-.946 2.418-2.157 2.418z"/>'
    '</svg>';

class DiscordRpcSetupSheet extends ConsumerStatefulWidget {
  const DiscordRpcSetupSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const DiscordRpcSetupSheet(),
    );
  }

  @override
  ConsumerState<DiscordRpcSetupSheet> createState() =>
      _DiscordRpcSetupSheetState();
}

class _DiscordRpcSetupSheetState extends ConsumerState<DiscordRpcSetupSheet> {
  final _tokenCtrl = TextEditingController();
  final _customNameCtrl = TextEditingController();
  final _customIconCtrl = TextEditingController();
  bool _customHydrated = false;
  bool _busy = false;
  bool _showManualToken = false;
  String? _error;

  @override
  void dispose() {
    _tokenCtrl.dispose();
    _customNameCtrl.dispose();
    _customIconCtrl.dispose();
    super.dispose();
  }

  Future<void> _openDiscord() async {
    setState(() => _error = null);
    try {
      await DiscordAppPresence.openDiscord();
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _signInDiscordOAuth() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(integrationsProvider.notifier).signInWithDiscordOAuth();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enableDiscord() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(integrationsProvider.notifier).enableDiscordApp();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connectManualToken() async {
    final token = _tokenCtrl.text.trim();
    if (token.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    await ref.read(integrationsProvider.notifier).connectDiscord(token);
    if (!mounted) return;
    _tokenCtrl.clear();
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final state = ref.watch(integrationsProvider);
    final ctrl = ref.read(integrationsProvider.notifier);
    final supportsOAuth = ctrl.supportsDiscordOAuth;

    final statusLabel = switch (state.discordStatus) {
      DiscordRpcStatus.connected => state.discordUsername.isNotEmpty
          ? 'Connected as ${state.discordUsername}'
          : 'Sharing on Discord',
      DiscordRpcStatus.ready => 'Ready to share when playing',
      DiscordRpcStatus.connecting => 'Connecting to Discord...',
      DiscordRpcStatus.error =>
        state.discordError.isNotEmpty ? state.discordError : 'Connection error',
      DiscordRpcStatus.disconnected => 'Disconnected',
    };

    return _IntegrationModalShell(
      title: 'Discord Rich Presence',
      subtitle:
          'Show "Listening to Skift" with track title, artist, and live progress bar.',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.discordConfigured) ...[
            _StatusCard(
              leadingIcon: Icons.headset_mic_rounded,
              title: statusLabel,
              subtitle: state.discordEnabled
                  ? 'Playback sharing enabled'
                  : 'Paused (toggle on to broadcast)',
              accent: state.discordStatus == DiscordRpcStatus.error
                  ? tokens.danger
                  : tokens.accent,
            ),
            if (ctrl.usesDiscordOAuth &&
                state.discordStatus == DiscordRpcStatus.error)
              TextButton(
                onPressed: _busy ? null : _signInDiscordOAuth,
                child: const Text('Reconnect with Discord'),
              )
            else if (ctrl.usesDiscordApp &&
                state.discordStatus == DiscordRpcStatus.error)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: _openDiscord,
                    child: const Text('Open Discord'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _enableDiscord,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            if (_error != null)
              Text(_error!, style: context.text.bodySmall?.copyWith(color: tokens.danger)),
            const SizedBox(height: 12),
            _SwitchRow(
              title: 'Broadcast Listening Status',
              subtitle: 'Share playback with Discord',
              value: state.discordEnabled,
              onChanged: ctrl.setDiscordEnabled,
            ),
            const SizedBox(height: 10),
            _SwitchRow(
              title: 'Show Track Progress Bar',
              subtitle: 'Include live start/end timestamps in Discord',
              value: state.discordShowTimestamps,
              onChanged: ctrl.setDiscordShowTimestamps,
            ),
            const SizedBox(height: 10),
            _SwitchRow(
              title: 'Keep Presence While Paused',
              subtitle: 'Display track as paused instead of clearing status',
              value: state.discordShowWhenPaused,
              onChanged: ctrl.setDiscordShowWhenPaused,
            ),
            const SizedBox(height: 14),
            Builder(
              builder: (context) {
                if (!_customHydrated) {
                  _customHydrated = true;
                  _customNameCtrl.text = state.discordCustomName;
                  _customIconCtrl.text = state.discordCustomIcon;
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Listening As · Listening to ${state.effectiveDiscordPresenceName}',
                      style: context.text.labelMedium?.copyWith(
                        color: tokens.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final preset in DiscordPresencePreset.values)
                          ChoiceChip(
                            label: Text(preset.label),
                            selected: state.discordPreset == preset,
                            onSelected: (_) => ctrl.setDiscordPreset(preset),
                          ),
                      ],
                    ),
                    if (state.discordPreset == DiscordPresencePreset.custom) ...[
                      const SizedBox(height: 10),
                      _StyledField(
                        controller: _customNameCtrl,
                        label: 'Custom Presence Name',
                        hint: 'e.g. Spotify Premium, Apple Music',
                      ),
                      const SizedBox(height: 8),
                      _StyledField(
                        controller: _customIconCtrl,
                        label: 'Badge Icon URL or Asset Key (optional)',
                        hint: 'https://.../icon.png or Discord asset key',
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 42,
                        child: FilledButton(
                          onPressed: () => ctrl.setDiscordCustomPresence(
                            name: _customNameCtrl.text,
                            icon: _customIconCtrl.text,
                          ),
                          child: const Text('Apply Custom Presence'),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => ctrl.disconnectDiscord(),
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.danger,
                side: BorderSide(color: tokens.danger.withValues(alpha: 0.45)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('Disconnect'),
            ),
          ] else ...[
            if (supportsOAuth) ...[
              Text(
                'Authorize Skift with your Discord account in your browser to broadcast live Rich Presence.',
                style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _busy ? null : _signInDiscordOAuth,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF5865F2),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        const Color(0xFF5865F2).withValues(alpha: 0.65),
                    disabledForegroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SvgPicture.string(
                              _kDiscordClydeGlyphSvg,
                              width: 20,
                              height: 20,
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Sign in with Discord',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() => _showManualToken = !_showManualToken),
                child: Text(
                  _showManualToken
                      ? 'Hide manual token'
                      : 'Enter token manually instead',
                ),
              ),
            ],
            if (_error != null && _error!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: context.text.bodySmall?.copyWith(color: tokens.danger),
              ),
            ],
            if (_error == null && state.discordError.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                state.discordError,
                style: context.text.bodySmall?.copyWith(color: tokens.danger),
              ),
            ],
            if (!supportsOAuth || _showManualToken) ...[
              const SizedBox(height: 8),
              _StyledField(
                controller: _tokenCtrl,
                label: 'Discord Token',
                hint: 'Stored encrypted on-device only',
                obscure: true,
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 46,
                child: FilledButton(
                  onPressed: _busy ? null : _connectManualToken,
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.accent,
                    foregroundColor: tokens.onAccent,
                    disabledBackgroundColor: tokens.accent,
                    disabledForegroundColor: tokens.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _busy
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.onAccent,
                          ),
                        )
                      : const Text(
                          'Connect with Token',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class HomeWidgetSetupSheet extends ConsumerWidget {
  const HomeWidgetSetupSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const HomeWidgetSetupSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final state = ref.watch(integrationsProvider);
    final playback = ref.watch(audioControllerProvider);
    final ctrl = ref.read(integrationsProvider.notifier);
    final track = playback.currentTrack;

    return _IntegrationModalShell(
      title: 'Home-Screen Music Widget',
      subtitle:
          'Control playback and view live artwork straight from your Android home screen.',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live preview of the native Android widget card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF14141D),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFF242433),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.music_note_rounded,
                    color: tokens.accent,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        playback.isPlaying ? 'NOW PLAYING' : 'SKIFT',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                          color: tokens.accent,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        track != null ? context.musicTitle(track.title) : 'Nothing Playing',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        track != null ? context.musicArtist(track.artist) : 'Tap to open Skift',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFA1A6B8),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.skip_previous_rounded,
                  color: Colors.white.withValues(alpha: 0.9),
                  size: 22,
                ),
                const SizedBox(width: 6),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: tokens.accent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    playback.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: tokens.onAccent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.skip_next_rounded,
                  color: Colors.white.withValues(alpha: 0.9),
                  size: 22,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            state.activeHomeWidgetCount > 0
                ? '${state.activeHomeWidgetCount} Skift widget(s) currently active on your home screen.'
                : 'Long-press your Android home screen → Widgets → Skift Music, or pin it directly below.',
            style: context.text.bodySmall?.copyWith(
              color: tokens.inkMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              onPressed: state.homeWidgetPinSupported
                  ? () async {
                      final ok = await ctrl.requestPinHomeWidget();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Follow the launcher prompt to place the Skift widget.'
                                : 'Add Skift Music manually from your launcher Widgets drawer.',
                          ),
                        ),
                      );
                    }
                  : null,
              icon: const Icon(Icons.widgets_rounded, size: 18),
              style: FilledButton.styleFrom(
                backgroundColor: tokens.accent,
                foregroundColor: tokens.onAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              label: Text(
                state.homeWidgetPinSupported
                    ? 'Add Widget to Home Screen'
                    : 'Add via Launcher Widgets Drawer',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IntegrationModalShell extends StatelessWidget {
  const _IntegrationModalShell({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isMR = tokens.isMinxM3e;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? SkiftPalette.graphite
            : isMR
                ? MinxPalette.groupedSurface(context)
                : tokens.surface,
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(isMR ? 28 : 26)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.text.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: context.text.bodySmall?.copyWith(
                  color: tokens.inkMuted,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.leadingIcon,
    required this.title,
    required this.subtitle,
    required this.accent,
  });

  final IconData leadingIcon;
  final String title;
  final String subtitle;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isMR = tokens.isMinxM3e;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isMR
            ? MinxPalette.elevatedFill(context)
            : accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMR
              ? MinxPalette.glassBorder(context)
              : accent.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Icon(leadingIcon, color: accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: context.text.bodySmall?.copyWith(
                    color: tokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: context.text.bodySmall?.copyWith(
                  color: tokens.inkMuted,
                ),
              ),
            ],
          ),
        ),
        SkiftLuxurySwitch(value: value, onChanged: onChanged),
      ],
    );
  }
}

class _StyledField extends StatelessWidget {
  const _StyledField({
    required this.controller,
    required this.label,
    required this.hint,
    this.obscure = false,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return TextField(
      controller: controller,
      obscureText: obscure,
      style: context.text.bodyMedium?.copyWith(color: tokens.ink),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: tokens.surfaceHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.border),
        ),
      ),
    );
  }
}
