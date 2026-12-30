import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/launcher_icon.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import 'artwork_choice.dart';

class LauncherPicker extends ConsumerStatefulWidget {
  const LauncherPicker({super.key});

  @override
  ConsumerState<LauncherPicker> createState() => _LauncherPickerState();
}

class _LauncherPickerState extends ConsumerState<LauncherPicker> {
  LauncherIcon? current, pending;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (LauncherIcons.supported) _load();
  }

  Future<void> _load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final icon = await LauncherIcons.current();
      final saved = await LauncherIcons.pending();
      if (mounted) {
        setState(() {
          current = icon;
          pending = saved;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to read the launcher icon.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _confirm(LauncherIcon icon) async {
    final close = LauncherIcons.canClose;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            icon: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset(icon.asset, width: 72, height: 72),
              ),
            ),
            title: Text('Use the ${icon.label} icon?'),
            content: Text(
              close
                  ? 'Skift will change the icon, stop playback and close. '
                      'Reopen Skift from your home screen to see the splash.'
                  : 'The icon will change now. To see the splash, close Skift '
                      'from the app switcher and reopen it.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(close ? 'Apply & close' : 'Apply'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _select(LauncherIcon icon) async {
    if (busy || current == null) return;
    if (icon == current && pending == null) return;
    if (icon != current && (!await _confirm(icon) || !mounted)) return;
    setState(() {
      busy = true;
      error = null;
    });
    var failure = 'Could not change the icon. Please try again.';
    try {
      // A choice saved by an older version must not undo this selection.
      if (pending != null) {
        await LauncherIcons.stage(null);
        if (mounted) setState(() => pending = null);
      }
      if (!mounted || icon == current) return;
      final audio = LauncherIcons.canClose
          ? ref.read(audioControllerProvider.notifier)
          : null;
      if (audio != null) {
        failure = 'Could not save playback. The icon was not changed.';
        await audio.sessions.flush(reportFailure: true);
      }
      failure = 'Could not change the icon. Please try again.';
      await LauncherIcons.apply(icon);
      if (mounted) setState(() => current = icon);
      if (audio != null) {
        failure = 'Icon changed. Close Skift manually and reopen it.';
        await audio.stop();
        await audio.sessions.flush();
        await LauncherIcons.closeAfterChange(icon);
      }
    } catch (exception) {
      debugPrint('Icon change: $exception');
      if (mounted) setState(() => error = failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = pending ?? current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, bounds) {
            final compact = bounds.maxWidth < 304 ||
                MediaQuery.textScalerOf(context).scale(13) > 16;
            final columns = compact ? 2 : 3;
            return Wrap(
              runSpacing: 16,
              children: [
                for (final icon in LauncherIcon.values)
                  SizedBox(
                    width: bounds.maxWidth / columns,
                    child: ArtworkChoice(
                      key: Key('launcher_${icon.name}'),
                      asset: icon.asset,
                      label: icon.label,
                      selected: icon == selected,
                      onTap:
                          current == null || busy ? null : () => _select(icon),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Text(
          !LauncherIcons.supported
              ? 'You can change your app icon on Android and iOS.'
              : LauncherIcons.canClose
                  ? 'Applying an icon stops playback and closes Skift. Your home screen may take a moment to update.'
                  : 'Choose an icon for your home screen.',
          style: context.text.bodySmall?.copyWith(fontSize: 13, height: 1.35),
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          ListTile(
            title: Text(error!),
            trailing: TextButton(onPressed: _load, child: const Text('Retry')),
          ),
        if (pending != null && current != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.restart_alt_rounded),
            title: Text('${pending!.label} after restart'),
            trailing: TextButton(
              onPressed: busy ? null : () => _select(current!),
              child: const Text('Cancel'),
            ),
          ),
      ],
    );
  }
}
