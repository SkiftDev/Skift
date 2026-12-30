import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/skift_eq_codec.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import 'sound_lab_minimal_widgets.dart';

enum _Format {
  preset(
    'Copy EQ JSON',
    'Bands, bass & treble',
    'skift_eq_export_json_btn',
    'lab_save_json',
  ),
  apo(
    'Copy APO text',
    'Filters & preamp only',
    'skift_eq_export_apo_btn',
    'lab_save_apo',
  ),
  backup(
    'Copy full backup',
    'EQ settings, presets and device rules',
    'lab_export_full_eq_copy',
    'lab_export_full_eq_file',
  );

  const _Format(this.title, this.detail, this.copyKey, this.saveKey);
  final String title, detail, copyKey, saveKey;
}

class EqPresetSheet extends ConsumerStatefulWidget {
  const EqPresetSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? SkiftPalette.graphite
          : SoundLabMinimalPalette.lightCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const EqPresetSheet(),
    );
  }

  @override
  ConsumerState<EqPresetSheet> createState() => _EqPresetSheetState();
}

class _EqPresetSheetState extends ConsumerState<EqPresetSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  bool _error = false;
  String? _message;

  AudioFxNotifier get _ctrl => ref.read(audioFxProvider.notifier);

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    var error = false;
    try {
      message = await action();
    } on FormatException catch (e) {
      message = e.message;
      error = true;
    } on PlatformException catch (e) {
      message = e.message ?? 'Could not access the file or clipboard.';
      error = true;
    } catch (_) {
      message = 'Could not transfer the preset. Check the file and try again.';
      error = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
      _error = error;
    });
    if (message != null && _scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<String?> _export(_Format format, {required bool save}) async {
    // Read at tap time so exporting just after an import uses the new tuning.
    final fx = ref.read(audioFxProvider);
    final name = format == _Format.backup
        ? 'Skift Equalizer Settings'
        : fx.activeSavedPreset?.name ??
            (fx.eqMode == EqMode.parametric
                ? 'Skift PEQ'
                : fx.activeEqPresetLabel);
    final data = switch (format) {
      _Format.preset =>
        SkiftEqCodec.exportPresetJson(fx, presetName: name),
      _Format.apo =>
        SkiftEqCodec.exportEqualizerApoTxt(fx, presetName: name),
      _Format.backup => _ctrl.exportFullEqualizerJson(),
    };
    final json = format != _Format.apo;
    final ext = json ? '.json' : '.txt';
    final clean = name
        .replaceAll(RegExp(r'[^A-Za-z0-9._ -]+'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final base = clean.isEmpty ? 'Skift EQ' : clean;
    final file = base.toLowerCase().endsWith(ext) ? base : '$base$ext';
    if (!save) {
      await Clipboard.setData(ClipboardData(text: data));
      return switch (format) {
        _Format.preset => 'Copied “$name” as EQ JSON.',
        _Format.apo => 'Copied “$name” as EqualizerAPO text.',
        _Format.backup => 'Copied the full EQ backup.',
      };
    }
    final result = await const MethodChannel('com.skift.app/share')
        .invokeMethod<String>('saveEqPreset', {
      'json': json,
      'text': data,
      'fileName': file,
    });
    return result == 'file' ? 'Saved $file.' : null;
  }

  Future<String?> _pickFile() async {
    const group = XTypeGroup(label: 'EQ presets', extensions: ['json', 'txt']);
    final file = await openFile(acceptedTypeGroups: const [group]);
    if (file == null || !mounted) return null;
    final content = utf8.decode(await file.readAsBytes(), allowMalformed: true);
    if (!mounted) return null;
    return _import(
      content,
      file.name
          .replaceFirst(RegExp(r'\.(json|txt)$', caseSensitive: false), ''),
    );
  }

  Future<String?> _import(String text, String name) async {
    final backup = SkiftEqCodec.parseFullEqualizerJson(text);
    if (backup != null) {
      await _ctrl.importFullEqualizerSettings(backup);
      final rules = backup.deviceAssignments.length +
          (backup.globalAssignment == null ? 0 : 1);
      return 'Restored EQ settings. Presets ${backup.savedPresets.length} · Device rules $rules';
    }
    final presets = SkiftEqCodec.parseAny(text, fallbackName: name);
    if (presets.isEmpty) {
      throw const FormatException(
        'No preset found. Use EQ JSON or EqualizerAPO filter text.',
      );
    }
    var chosen = presets.first;
    if (presets.length > 1) {
      final choice = await showDialog<int>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: const Text('Choose a preset'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, -1),
              child: Text(
                'Import all (${presets.length} presets)',
                style: TextStyle(
                  color: SoundLabMinimalPalette.switchAccent(dialog),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Divider(height: 1),
            for (var i = 0; i < presets.length; i++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, i),
                child: Text(presets[i].name),
              ),
          ],
        ),
      );
      if (choice == null || !mounted) return null;
      if (choice < 0) {
        await _ctrl.importMultiplePresets(presets);
        return 'Imported all ${presets.length} presets.';
      }
      chosen = presets[choice];
    }
    await _ctrl.applyImportedPreset(chosen);
    return 'Applied “${chosen.name}”.';
  }

  Future<String?> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return null;
    if (data?.text?.trim().isNotEmpty != true) {
      throw const FormatException('Copy a preset first, then tap Paste.');
    }
    _input.text = data!.text!;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final current =
        ref.watch(audioFxProvider.select((fx) => fx.activeEqPresetLabel));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final line = SoundLabMinimalPalette.hairline(context);
    final surface =
        dark ? const Color(0xFF1B1E25) : SoundLabMinimalPalette.lightWell;
    final mint = dark ? const Color(0xFF69F3C8) : const Color(0xFF00694F);
    final blue = dark ? const Color(0xFF75CDFF) : const Color(0xFF00679F);
    final purple = dark ? const Color(0xFFBDADFF) : const Color(0xFF5B45AF);
    final statusColor = _error ? SkiftPalette.coralRed : mint;
    final titleStyle = context.text.titleSmall?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: fg,
    );
    final detailStyle =
        context.text.bodySmall?.copyWith(fontSize: 12, color: muted);

    Widget heading(String label, IconData icon, Color color, {String? preset}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(width: 6),
            Text(label, style: titleStyle?.copyWith(fontSize: 16)),
            if (preset != null) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  preset,
                  style: detailStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ],
        ),
      );
    }

    Widget exportRow(_Format format) {
      final color = switch (format) {
        _Format.preset => mint,
        _Format.apo => blue,
        _Format.backup => purple,
      };
      final fileType = switch (format) {
        _Format.preset => 'EQ JSON',
        _Format.apo => 'APO text',
        _Format.backup => 'full EQ backup',
      };
      return Row(
        children: [
          Expanded(
            child: InkWell(
              key: Key(format.copyKey),
              onTap: () => _run(() => _export(format, save: false)),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: color.withAlpha(26),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.copy_rounded, size: 18, color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(format.title, style: titleStyle),
                          const SizedBox(height: 2),
                          Text(format.detail, style: detailStyle),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
            Tooltip(
              message: 'Save $fileType to a file',
              child: TextButton.icon(
                key: Key(format.saveKey),
                onPressed: () => _run(() => _export(format, save: true)),
                style: TextButton.styleFrom(
                  foregroundColor: color,
                  backgroundColor: color.withAlpha(20),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: const Icon(Icons.file_download_outlined, size: 17),
                label: const Text('Save'),
              ),
            ),
            const SizedBox(width: 10),
          ],
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Import & Export EQ Presets',
                      style: context.text.titleLarge?.copyWith(
                        color: fg,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.3,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    color: muted,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 21),
                  ),
                ],
              ),
              if (_busy && ModalRoute.isCurrentOf(context) == true)
                LinearProgressIndicator(color: mint, minHeight: 2),
              if (_message != null)
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: statusColor.withAlpha(22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _error
                              ? Icons.error_outline
                              : Icons.check_circle_outline,
                          color: statusColor,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _message!,
                            style: detailStyle?.copyWith(color: fg),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              heading('Import', Icons.south_west_rounded, mint),
              Material(
                color: mint.withAlpha(dark ? 24 : 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: mint.withAlpha(65)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('eq_import_file'),
                  onTap: () => _run(_pickFile),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.folder_open_rounded, color: mint, size: 25),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Open preset or backup', style: titleStyle),
                              Text(
                                'EQ JSON or EqualizerAPO .txt',
                                style: detailStyle,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: mint),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('skift_eq_import_text_field'),
                      controller: _input,
                      minLines: 1,
                      maxLines: 3,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: detailStyle?.copyWith(color: fg),
                      decoration: InputDecoration(
                        hintText: 'Paste preset text',
                        hintStyle: detailStyle,
                        filled: true,
                        fillColor: surface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(color: line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(color: mint),
                        ),
                        suffixIcon: IconButton(
                          tooltip: 'Paste from clipboard',
                          icon: Icon(
                            Icons.content_paste_rounded,
                            size: 19,
                            color: muted,
                          ),
                          onPressed: () => _run(_paste),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('skift_eq_import_apply_btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: mint,
                      foregroundColor: dark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    onPressed: () =>
                        _run(() => _import(_input.text, 'Imported EQ')),
                    child: const Text('Apply'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              heading(
                'Export',
                Icons.north_east_rounded,
                blue,
                preset: current,
              ),
              Material(
                color: surface,
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.circular(18),
                child: Column(
                  children: [
                    for (final format in _Format.values) ...[
                      if (format != _Format.preset)
                        Divider(height: 1, indent: 60, color: line),
                      exportRow(format),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
