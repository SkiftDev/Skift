import 'package:flutter/services.dart';

import 'discord_rpc_service.dart';

/// Discord owns sign-in. The Social SDK acknowledges a connection only once
/// it has actually published an activity through the installed Discord app.
class DiscordAppPresence {
  DiscordAppPresence(this.onStatusChanged);

  static const channel = MethodChannel('com.skift.app/discord_presence');
  final void Function(DiscordRpcStatus, String) onStatusChanged;
  int _revision = 0;
  bool _ready = false;

  static Future<bool> isConfigured() async {
    try {
      return await channel.invokeMethod<bool>('isConfigured') == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> openDiscord() =>
      channel.invokeMethod<void>('openDiscord');

  Future<bool> prepare() async {
    final revision = ++_revision;
    _ready = false;
    onStatusChanged(DiscordRpcStatus.connecting, '');
    if (!await _invoke(revision, 'prepare')) return false;
    _ready = true;
    onStatusChanged(DiscordRpcStatus.ready, '');
    return true;
  }

  Future<void> update(Map<String, dynamic> packet) async {
    if (!_ready) return;
    final revision = ++_revision;
    final activities = packet['d']['activities'] as List;
    if (activities.isEmpty) {
      if (await _invoke(revision, 'clear')) {
        onStatusChanged(DiscordRpcStatus.ready, '');
      }
      return;
    }
    final activity = activities.single as Map<String, dynamic>;
    final timestamps = activity['timestamps'] as Map<String, int>?;
    onStatusChanged(DiscordRpcStatus.connecting, '');
    // The Social SDK expects Unix seconds. The existing playback packet
    // stores millisecond timestamps.
    if (await _invoke(revision, 'update', {
      'details': activity['details'],
      'state': activity['state'],
      if (timestamps != null) ...{
        for (final time in timestamps.entries) time.key: time.value ~/ 1000,
      },
    })) {
      onStatusChanged(DiscordRpcStatus.connected, '');
    }
  }

  Future<void> disconnect() async {
    _ready = false;
    final revision = ++_revision;
    if (await _invoke(revision, 'disconnect')) {
      onStatusChanged(DiscordRpcStatus.disconnected, '');
    }
  }

  Future<bool> _invoke(int revision, String method, [Object? args]) async {
    try {
      await channel.invokeMethod<void>(method, args);
      return revision == _revision;
    } on PlatformException catch (e) {
      if (revision == _revision) {
        onStatusChanged(
          DiscordRpcStatus.error,
          e.message ?? 'Discord is unavailable.',
        );
      }
    } on MissingPluginException {
      if (revision == _revision) {
        onStatusChanged(
          DiscordRpcStatus.error,
          'Discord app support is unavailable in this build.',
        );
      }
    }
    return false;
  }
}
