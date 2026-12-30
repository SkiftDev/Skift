import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LauncherIcon {
  original('Default'),
  snow('Snow'),
  arctic('Arctic'),
  amethyst('Amethyst'),
  coral('Coral'),
  matcha('Matcha');

  const LauncherIcon(this.label);
  final String label;
  String get asset => 'assets/brand/ic_$name.png';
}

class LauncherIcons {
  static final _active = ValueNotifier(LauncherIcon.original);
  static ValueListenable<LauncherIcon> get active => _active;

  static const _channel = MethodChannel('com.skift.app/launcher');
  static const _key = 'skift_pending_launcher_icon';
  static bool get canClose =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<LauncherIcon> current() async {
    final name = await _channel.invokeMethod<String>('current');
    final icon = LauncherIcon.values.byName(name!);
    _active.value = icon;
    return icon;
  }

  static Future<void> apply(LauncherIcon icon) async {
    await _channel.invokeMethod<void>('apply', icon.name);
    if (await current() != icon) {
      throw StateError('Launcher did not activate ${icon.name}');
    }
  }

  static Future<void> closeAfterChange(LauncherIcon icon) async {
    if (!canClose) return;
    await _channel.invokeMethod<void>('closeAfterIconChange', icon.name);
  }

  // Older installs may have a selection queued for the next launch.
  static Future<LauncherIcon?> pending() async {
    final name = (await SharedPreferences.getInstance()).getString(_key);
    return LauncherIcon.values.where((v) => v.name == name).firstOrNull;
  }

  static Future<void> stage(LauncherIcon? icon) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = icon == null
        ? await prefs.remove(_key)
        : await prefs.setString(_key, icon.name);
    if (!saved) throw StateError('Unable to save launcher icon');
  }

  static Future<bool> applyPending() async {
    if (!supported) return true;
    try {
      final icon = await pending();
      if (icon == null) return true;
      if (await current() != icon) {
        await apply(icon);
      }
      await stage(null);
      return true;
    } catch (error) {
      debugPrint('Could not change launcher icon: $error');
      return false;
    }
  }

  static Future<LauncherIcon> startupIcon() async {
    if (!supported) return LauncherIcon.original;
    await applyPending();
    try {
      return await current().timeout(const Duration(milliseconds: 600));
    } catch (error) {
      debugPrint('Unable to read the active launcher icon: $error');
      _active.value = LauncherIcon.original;
      return LauncherIcon.original;
    }
  }
}
