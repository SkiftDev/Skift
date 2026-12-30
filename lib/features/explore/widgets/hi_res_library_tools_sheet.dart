import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/flac_authenticity/flac_authenticity.dart';
import '../../../core/local/local_backup_service.dart';
import '../../../core/local/local_playlists_controller.dart';
import '../../../core/local/playlist_file_codec.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/classic_settings_icons.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';
import 'wifi_transfer_sheet.dart';

/// Polished modal sheet for Skift's offline-first Hi-Res Library & Backup tools:
/// - `.cue` split telemetry summary
/// - `.m3u` / `.m3u8` / `.pls` playlist import, playback & export
/// - SHA-256 verified Local JSON Backup & Restore
class HiResLibraryToolsSheet extends ConsumerStatefulWidget {
  const HiResLibraryToolsSheet({super.key});

  static Future<void> show(BuildContext context) {
    HapticFeedback.selectionClick();
    return showSkiftGlassFeatureModal<void>(
      context,
      barrierLabel: 'Dismiss Hi-Res & Local Backup',
      builder: (_) => const HiResLibraryToolsSheet(),
    );
  }

  @override
  ConsumerState<HiResLibraryToolsSheet> createState() =>
      _HiResLibraryToolsSheetState();
}

class _HiResLibraryToolsSheetState
    extends ConsumerState<HiResLibraryToolsSheet> {
  bool _busy = false;
  String? _statusMessage;
  bool _isError = false;

  void _setStatus(String msg, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = msg;
      _isError = error;
    });
  }

  Future<void> _importPlaylist() async {
    if (_busy || kIsWeb) return;
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final imported = await ref
          .read(localPlaylistsProvider.notifier)
          .pickAndImportPlaylistFile();
      if (imported != null) {
        _setStatus(
          'Imported "${imported.name}" (${imported.tracks.length} tracks · ${imported.format.label})',
        );
      }
    } catch (e) {
      _setStatus('Playlist import failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportLocalLibrary(LocalPlaylistFileFormat format) async {
    if (_busy || kIsWeb) return;
    HapticFeedback.selectionClick();
    final tracks = ref.read(localLibraryProvider).tracks;
    if (tracks.isEmpty) {
      _setStatus('No local tracks indexed yet to export.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final path = await ref
          .read(localPlaylistsProvider.notifier)
          .exportTracksToFile(
            playlistName: 'Skift Local Library',
            tracks: tracks,
            format: format,
          );
      if (path != null) {
        _setStatus('Exported ${tracks.length} tracks to .${format.extension}');
      }
    } catch (e) {
      _setStatus('Export failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportJsonBackup() async {
    if (_busy || kIsWeb) return;
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final loc = await getSaveLocation(
        suggestedName: 'skift_backup_$stamp.json',
      );
      if (loc != null && loc.path.isNotEmpty) {
        await LocalBackupService.exportToFile(loc.path);
        _setStatus('Saved SHA-256 verified backup JSON.');
      }
    } catch (e) {
      _setStatus('Backup export failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreJsonBackup() async {
    if (_busy || kIsWeb) return;
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      const group = XTypeGroup(label: 'Skift Backup', extensions: ['json']);
      final picked = await openFile(acceptedTypeGroups: const [group]);
      if (picked != null && picked.path.isNotEmpty) {
        final res = await LocalBackupService.restoreFromFile(picked.path);
        await ref.read(localPlaylistsProvider.notifier).reloadFromStorage();
        await ref.read(appSettingsProvider.notifier).reloadFromStorage();
        await ref.read(audioFxProvider.notifier).reloadFromStorage();
        await ref.read(themeModeProvider.notifier).reloadFromStorage();
        await ref.read(listeningTasteProvider.notifier).reloadFromStorage();
        await ref.read(radioVaultProvider.notifier).reloadFromStorage();
        _setStatus(
          'Restored ${res.restoredKeysCount} settings & library items.',
        );
      }
    } catch (e) {
      _setStatus('Restore failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final lib = ref.watch(localLibraryProvider);
    final playlists = ref.watch(localPlaylistsProvider);
    final flacAuth = ref.watch(flacAuthenticityProvider);
    final cueCount = lib.tracks.where((t) => t.isCueTrack).length;
    final flacPaths = lib.tracks
        .map((t) => t.localFilePath)
        .where((p) => p.toLowerCase().endsWith('.flac'))
        .toSet()
        .toList(growable: false);

    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);

    return SkiftGlassFeatureModal(
      key: const Key('hi_res_library_tools_sheet'),
      title: 'Hi-Res & Local Backup',
      subtitle: 'Offline playlists, CUE splits & verified snapshots',
      children: [
        if (_busy) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 2.5,
              color: tokens.accent,
              backgroundColor: softFill,
            ),
          ),
          const SizedBox(height: 8),
        ],

        // Compact 3-Column Segmented Telemetry Strip
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: line, width: 0.7),
          ),
          child: Row(
            children: [
              Expanded(
                child: _StatPillCard(
                  label: 'LOCAL',
                  value: '${lib.tracks.length}',
                ),
              ),
              Container(width: 0.65, height: 22, color: line),
              Expanded(
                child: _StatPillCard(
                  label: 'CUE SPLIT',
                  value: '$cueCount',
                ),
              ),
              Container(width: 0.65, height: 22, color: line),
              Expanded(
                child: _StatPillCard(
                  label: 'PLAYLISTS',
                  value: '${playlists.length}',
                ),
              ),
            ],
          ),
        ),

        if (_statusMessage != null) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: (_isError ? tokens.danger : tokens.accent).withAlpha(20),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (_isError ? tokens.danger : tokens.accent).withAlpha(88),
                width: 0.75,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _isError
                      ? Icons.error_outline_rounded
                      : Icons.check_circle_rounded,
                  size: 15.5,
                  color: _isError ? tokens.danger : tokens.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _statusMessage!,
                    style: context.text.bodySmall?.copyWith(
                      color: fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 9),

        // BiShare Direct Wi-Fi Audio Transfer Card
        _ToolsSectionCard(
          title: 'BISHARE · AUDIO TRANSFER',
          subtitle: 'Transfer downloaded songs, covers & lyrics over Wi-Fi.',
          child: _ToolsActionButton(
            key: const Key('hires_wifi_transfer_btn'),
            svgIcon: ClassicSettingsIcons.biShare,
            label: 'Open BiShare',
            backgroundColor: tokens.accent,
            foregroundColor: tokens.onAccent,
            disabled: _busy,
            onPressed: () {
              Navigator.of(context).pop();
              WifiTransferSheet.show(context);
            },
          ),
        ),

        const SizedBox(height: 9),

        // Section 1: Playlists Card
        _ToolsSectionCard(
          title: 'PLAYLISTS (.M3U8 / .PLS)',
          subtitle: 'Import external playlists or export your indexed library.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ToolsActionButton(
                key: const Key('hires_import_playlist_btn'),
                icon: Icons.playlist_add_rounded,
                label: 'Import .m3u8 / .pls Playlist',
                backgroundColor: tokens.accent,
                foregroundColor: tokens.onAccent,
                disabled: _busy,
                onPressed: _importPlaylist,
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: _ToolsActionButton(
                      key: const Key('hires_export_m3u8_btn'),
                      icon: Icons.file_upload_outlined,
                      label: 'Export .m3u8',
                      backgroundColor: softFill,
                      foregroundColor: fg,
                      borderColor: line,
                      disabled: _busy,
                      onPressed: () =>
                          _exportLocalLibrary(LocalPlaylistFileFormat.m3u8),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: _ToolsActionButton(
                      key: const Key('hires_export_pls_btn'),
                      icon: Icons.file_upload_outlined,
                      label: 'Export .pls',
                      backgroundColor: softFill,
                      foregroundColor: fg,
                      borderColor: line,
                      disabled: _busy,
                      onPressed: () =>
                          _exportLocalLibrary(LocalPlaylistFileFormat.pls),
                    ),
                  ),
                ],
              ),
              if (playlists.isNotEmpty) ...[
                const SizedBox(height: 9),
                Divider(height: 0.65, thickness: 0.65, color: line),
                const SizedBox(height: 2),
                for (var i = 0; i < playlists.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          Icons.queue_music_rounded,
                          color: tokens.accent,
                          size: 19,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                playlists[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodyMedium?.copyWith(
                                  color: fg,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${playlists[i].tracks.length} tracks · ${playlists[i].format.label}',
                                style: SkiftTheme.mono(
                                  color: muted,
                                  size: 9.8,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Play playlist',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.play_circle_filled_rounded,
                            color: tokens.accent,
                            size: 24,
                          ),
                          onPressed: () {
                            final pl = playlists[i];
                            if (pl.tracks.isEmpty) return;
                            ref
                                .read(audioControllerProvider.notifier)
                                .playTrack(pl.tracks.first, queue: pl.tracks);
                            Navigator.of(context).pop();
                          },
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: muted,
                            size: 19,
                          ),
                          onPressed: () => ref
                              .read(localPlaylistsProvider.notifier)
                              .removePlaylist(playlists[i].id),
                        ),
                      ],
                    ),
                  ),
                  if (i < playlists.length - 1)
                    Divider(height: 0.6, thickness: 0.6, color: line),
                ],
              ],
            ],
          ),
        ),

        const SizedBox(height: 9),

        // Section 2: FLAC Authenticity & Integrity Scanner
        _ToolsSectionCard(
          title: 'FLAC AUTHENTICITY',
          subtitle:
              'Detect fake transcodes, upsampled Hi-Res & CRC errors.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (flacAuth.isBatchScanning) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 3.5,
                    value: flacAuth.batchTotal > 0
                        ? flacAuth.batchCompleted / flacAuth.batchTotal
                        : null,
                    color: tokens.accent,
                    backgroundColor: line,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Scanning ${flacAuth.batchCompleted} / ${flacAuth.batchTotal} FLAC files…',
                  style: SkiftTheme.mono(
                    color: muted,
                    size: 9.8,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                _ToolsActionButton(
                  key: const Key('hires_cancel_flac_scan_btn'),
                  icon: Icons.stop_circle_outlined,
                  label: 'Cancel FLAC Scan',
                  backgroundColor: tokens.danger.withAlpha(22),
                  foregroundColor: tokens.danger,
                  borderColor: tokens.danger.withAlpha(110),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(flacAuthenticityProvider.notifier)
                        .cancelBatchScan();
                  },
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: _ToolsActionButton(
                        key: const Key('hires_scan_flac_fast_btn'),
                        icon: Icons.graphic_eq_rounded,
                        label: 'Scan ${flacPaths.length} FLACs',
                        backgroundColor: tokens.accent,
                        foregroundColor: tokens.onAccent,
                        disabled: _busy || kIsWeb || flacPaths.isEmpty,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(flacAuthenticityProvider.notifier)
                              .scanBatch(
                                flacPaths,
                                mode: FlacIntegrityMode.fast,
                              );
                        },
                      ),
                    ),
                    if (flacAuth.resultsByPath.isNotEmpty) ...[
                      const SizedBox(width: 7),
                      Expanded(
                        child: _ToolsActionButton(
                          key: const Key('hires_clear_flac_cache_btn'),
                          icon: Icons.delete_sweep_outlined,
                          label: 'Clear Cache',
                          backgroundColor: softFill,
                          foregroundColor: fg,
                          borderColor: line,
                          disabled: _busy,
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(flacAuthenticityProvider.notifier)
                                .clearCache();
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (flacAuth.resultsByPath.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 5,
                  children: [
                    _ScanCountChip(
                      label: 'AUTHENTIC',
                      count: flacAuth.authenticCount,
                      color: const Color(0xFF4ADE80),
                      icon: Icons.verified_rounded,
                      classicSvg: ClassicSettingsIcons.verifiedSeal,
                    ),
                    _ScanCountChip(
                      label: 'TRANSCODE',
                      count: flacAuth.transcodeCount,
                      color: tokens.danger,
                      icon: Icons.warning_amber_rounded,
                      classicSvg: ClassicSettingsIcons.removeCircle,
                    ),
                    _ScanCountChip(
                      label: 'UPSAMPLED',
                      count: flacAuth.upsampledCount +
                          flacAuth.fakeBitDepthCount,
                      color: const Color(0xFFF5B85B),
                      icon: Icons.trending_up_rounded,
                      classicSvg: ClassicSettingsIcons.waveform,
                    ),
                    _ScanCountChip(
                      label: 'CORRUPT',
                      count: flacAuth.corruptedCount,
                      color: tokens.danger,
                      icon: Icons.cancel_outlined,
                      classicSvg: ClassicSettingsIcons.removeCircle,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 9),

        // Section 3: Local JSON Backup Card
        _ToolsSectionCard(
          title: 'LOCAL BACKUP & RESTORE',
          subtitle:
              'SHA-256 snapshot of folders, playlists, FX & settings.',
          child: Row(
            children: [
              Expanded(
                child: _ToolsActionButton(
                  key: const Key('hires_export_backup_btn'),
                  icon: Icons.save_alt_rounded,
                  label: 'Export Backup',
                  backgroundColor: tokens.accent,
                  foregroundColor: tokens.onAccent,
                  disabled: _busy,
                  onPressed: _exportJsonBackup,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _ToolsActionButton(
                  key: const Key('hires_restore_backup_btn'),
                  icon: Icons.restore_rounded,
                  label: 'Restore Backup',
                  backgroundColor: softFill,
                  foregroundColor: fg,
                  borderColor: line,
                  disabled: _busy,
                  onPressed: _restoreJsonBackup,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ScanCountChip extends StatelessWidget {
  const _ScanCountChip({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
    required this.classicSvg,
  });

  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final String classicSvg;

  @override
  Widget build(BuildContext context) {
    final useClassicSvg = !context.tokens.isMinxM3e;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (useClassicSvg)
          ClassicSettingsIcons.build(
            classicSvg,
            context: context,
            size: 13.5,
            color: color,
          )
        else
          Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Text(
          '$label: $count',
          style: SkiftTheme.mono(
            color: color,
            size: 9.6,
            weight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _StatPillCard extends StatelessWidget {
  const _StatPillCard({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: context.text.titleMedium?.copyWith(
            fontFamily: 'Urbanist',
            color: fg,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: SkiftTheme.mono(
            color: muted,
            size: 8.4,
            weight: FontWeight.w700,
            letterSpacing: 0.55,
          ),
        ),
      ],
    );
  }
}

class _ToolsSectionCard extends StatelessWidget {
  const _ToolsSectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      decoration: BoxDecoration(
        color: SkiftGlassFeatureModal.cardFill(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: SkiftGlassFeatureModal.hairline(context),
          width: 0.7,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: SkiftTheme.mono(
              color: muted,
              size: 9.2,
              weight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: context.text.bodySmall?.copyWith(
              color: muted,
              fontSize: 11.2,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _ToolsActionButton extends StatelessWidget {
  const _ToolsActionButton({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onPressed,
    this.icon,
    this.svgIcon,
    this.borderColor,
    this.disabled = false,
    super.key,
  }) : assert(icon != null || svgIcon != null);

  final IconData? icon;
  final String? svgIcon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final bool disabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final effectiveFg =
        disabled ? foregroundColor.withAlpha(110) : foregroundColor;
    return Material(
      color: disabled ? backgroundColor.withAlpha(120) : backgroundColor,
      borderRadius: BorderRadius.circular(10.5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled ? null : onPressed,
        child: Container(
          height: 37,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10.5),
            border: borderColor != null
                ? Border.all(color: borderColor!, width: 0.75)
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (svgIcon != null)
                ClassicSettingsIcons.build(
                  svgIcon!,
                  context: context,
                  size: 16,
                  color: effectiveFg,
                )
              else if (icon != null)
                Icon(icon, size: 15.5, color: effectiveFg),
              const SizedBox(width: 6.5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    color: effectiveFg,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
