import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/skift_sound_lab_dsp.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/models/audio_quality_catalog.dart';
import '../../../core/models/media_track.dart';
import '../../../core/network/resolved_audio_stream.dart';
import '../../../core/providers/audio_provider_extensions_controller.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/inline_svg_icons.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import 'audio_provider_extensions_sheet.dart';
import 'spatial_audio_services_widgets.dart';

const String _kFontFamily = 'Urbanist';
const Color _kChampagne = Color(0xFFEBDDC3);
const Color _kEmerald = Color(0xFF4ADE80);

final ui.ImageFilter _kQualityGlassBlur =
    ui.ImageFilter.blur(sigmaX: 27, sigmaY: 27);

/// High-contrast, luminous foreground & frosted-surface palette tuned for the
/// clear liquid-glass modal so every label stays legible over bright or dark art.
class _QualityGlassInk {
  const _QualityGlassInk({
    required this.isDark,
    required this.fg,
    required this.muted,
    required this.cardBg,
    required this.cardBorder,
    required this.pillBg,
    required this.pillBorder,
    required this.divider,
    required this.shadows,
  });

  factory _QualityGlassInk.of(bool isDark) {
    return _QualityGlassInk(
      isDark: isDark,
      fg: isDark ? Colors.white : const Color(0xFF0B0C10),
      muted: isDark ? Colors.white.withAlpha(206) : const Color(0xFF3C3C43),
      cardBg: isDark ? Colors.white.withAlpha(20) : Colors.white.withAlpha(192),
      cardBorder:
          isDark ? Colors.white.withAlpha(44) : Colors.white.withAlpha(244),
      pillBg: isDark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(10),
      pillBorder:
          isDark ? Colors.white.withAlpha(46) : Colors.black.withAlpha(14),
      divider: isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(16),
      shadows: isDark
          ? const [
              Shadow(
                color: Color(0x88000000),
                blurRadius: 7,
                offset: Offset(0, 0.8),
              ),
            ]
          : null,
    );
  }

  final bool isDark;
  final Color fg;
  final Color muted;
  final Color cardBg;
  final Color cardBorder;
  final Color pillBg;
  final Color pillBorder;
  final Color divider;
  final List<Shadow>? shadows;
}

/// Compact floating liquid-glass Audio Quality & Stream Picker popover,
/// matching the More, Appearance, and Artwork Studio floating modals.
class QualityPickerSheet extends ConsumerStatefulWidget {
  const QualityPickerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss Audio Quality',
      barrierColor: Colors.black.withAlpha(22),
      transitionDuration: MinxM3ePlayerMotion.glassDuration,
      pageBuilder: (dialogContext, anim, secondaryAnim) {
        return const SafeArea(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 18),
              child: Material(
                type: MaterialType.transparency,
                child: QualityPickerSheet(),
              ),
            ),
          ),
        );
      },
      transitionBuilder: MinxM3ePlayerMotion.glassDialogTransition,
    );
  }

  @override
  ConsumerState<QualityPickerSheet> createState() => _QualityPickerSheetState();
}

class _QualityPickerSheetState extends ConsumerState<QualityPickerSheet> {
  TrackQualityBundle? _bundle;
  bool _loadingStreams = false;
  int _inspectSeq = 0;

  @override
  void initState() {
    super.initState();
    final audioCtrl = ref.read(audioControllerProvider.notifier);
    final track = ref.read(audioControllerProvider).currentTrack;
    if (track != null && !track.isLocal && !track.isLive) {
      final cached = audioCtrl.cachedQualityBundleFor(track.id);
      if (cached != null) {
        _bundle = cached;
        _loadingStreams = false;
      } else {
        unawaited(_inspectTrack(track));
      }
    }
  }

  Future<void> _inspectTrack(
    MediaTrack track, {
    bool forceRefresh = false,
  }) async {
    final seq = ++_inspectSeq;
    setState(() => _loadingStreams = true);
    try {
      final bundle = await ref
          .read(audioControllerProvider.notifier)
          .inspectStreamsForTrack(track, forceRefresh: forceRefresh);
      if (!mounted || seq != _inspectSeq) return;
      setState(() {
        _bundle = bundle;
        _loadingStreams = false;
      });
    } catch (_) {
      if (!mounted || seq != _inspectSeq) return;
      setState(() => _loadingStreams = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isMinx = tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = _QualityGlassInk.of(isDark);
    final fg = ink.fg;
    final muted = ink.muted;
    final textShadows = ink.shadows;
    final accent = isMinx
        ? (MinxPalette.isExpressive(context)
            ? MinxPalette.expressivePrimary(context)
            : (isDark ? _kChampagne : tokens.accent))
        : (isDark ? _kChampagne : tokens.accent);
    final cardBg = ink.cardBg;
    final cardBorder = ink.cardBorder;

    final playbackSnap = ref.watch(
      audioControllerProvider.select(
        (s) => (
          track: s.currentTrack,
          activeStream: s.activeStream,
          activeStreamSource: s.activeStreamSource,
          qualityFallbackNotice: s.qualityFallbackNotice,
          isSwitchingQuality: s.isSwitchingQuality,
        ),
      ),
    );
    final fx = ref.watch(audioFxProvider);
    final fxCtrl = ref.read(audioFxProvider.notifier);
    final audioCtrl = ref.read(audioControllerProvider.notifier);
    final capabilities =
        ref.watch(audioServiceCapabilitiesProvider).valueOrNull;

    final track = playbackSnap.track;
    final canInspectOnline = track != null && !track.isLocal && !track.isLive;
    final activeStream = playbackSnap.activeStream;
    final pinned = track != null ? audioCtrl.pinnedStreamFor(track.id) : null;
    final formats = _bundle?.formats ?? const <ResolvedAudioStream>[];
    final fallbackNotice = playbackSnap.qualityFallbackNotice ??
        ((_bundle != null && !_bundle!.matchedRequested)
            ? _bundle!.fallbackReason
            : '');

    final isLosslessActive = activeStream?.isLossless == true ||
        activeStream?.isHiRes == true ||
        fx.quality.wantsLossless;
    final sheetAccent = isLosslessActive ? _kChampagne : accent;

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(440.0, screenSize.width - 24.0);
    final maxModalHeight = math.max(
      320.0,
      math.min(
        math.min(usableH * 0.84, 720.0),
        usableH - 36.0,
      ),
    );
    const modalRadius = BorderRadius.all(Radius.circular(28));

    final baseTheme = Theme.of(context);
    final glassTokens = tokens.copyWith(
      ink: fg,
      inkMuted: muted,
      surface: cardBg,
      surfaceHigh: cardBg,
      border: cardBorder,
    );
    TextStyle? crispStyle(TextStyle? style, {bool isMuted = false}) {
      if (style == null) return null;
      return style.copyWith(
        color: isMuted ? muted : fg,
        shadows: textShadows,
      );
    }
    final glassTheme = baseTheme.copyWith(
      textTheme: baseTheme.textTheme.copyWith(
        titleLarge: crispStyle(baseTheme.textTheme.titleLarge),
        titleMedium: crispStyle(baseTheme.textTheme.titleMedium),
        titleSmall: crispStyle(baseTheme.textTheme.titleSmall),
        bodyLarge: crispStyle(baseTheme.textTheme.bodyLarge),
        bodyMedium: crispStyle(baseTheme.textTheme.bodyMedium),
        bodySmall: crispStyle(baseTheme.textTheme.bodySmall, isMuted: true),
        labelLarge: crispStyle(baseTheme.textTheme.labelLarge),
        labelMedium: crispStyle(baseTheme.textTheme.labelMedium),
        labelSmall: crispStyle(baseTheme.textTheme.labelSmall, isMuted: true),
      ),
      extensions: [
        for (final ext in baseTheme.extensions.values)
          ext is SkiftThemeTokens ? glassTokens : ext,
      ],
    );

    return Container(
      key: const Key('quality_picker_sheet'),
      width: modalWidth,
      constraints: BoxConstraints(maxHeight: maxModalHeight),
      decoration: BoxDecoration(
        borderRadius: modalRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 76 : 24),
            blurRadius: 36,
            spreadRadius: -2,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: modalRadius,
          child: BackdropFilter(
            filter: _kQualityGlassBlur,
            child: Stack(
              children: [
                // Balanced optical liquid-glass body with uniform top-to-bottom contrast.
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: modalRadius,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        stops: const [0.0, 0.45, 1.0],
                        colors: isDark
                            ? [
                                const Color(0xFF232733).withAlpha(128),
                                const Color(0xFF1A1E29).withAlpha(142),
                                const Color(0xFF10131C).withAlpha(158),
                              ]
                            : [
                                Colors.white.withAlpha(218),
                                const Color(0xFFF6F7FC).withAlpha(204),
                                Colors.white.withAlpha(224),
                              ],
                      ),
                      border: Border.all(
                        color: Colors.white.withAlpha(isDark ? 64 : 216),
                        width: 0.65,
                      ),
                    ),
                  ),
                ),
                // Subtle diagonal wet-glass specular refraction sweep (no top/bottom haze).
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: modalRadius,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: const [0.0, 0.18, 0.86, 1.0],
                          colors: [
                            Colors.white.withAlpha(isDark ? 20 : 96),
                            Colors.white.withAlpha(isDark ? 5 : 28),
                            Colors.transparent,
                            Colors.white.withAlpha(isDark ? 4 : 26),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Tight top & bottom liquid-glass meniscus rim glint.
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: modalRadius,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.05, 0.96, 1.0],
                          colors: [
                            Colors.white.withAlpha(isDark ? 18 : 88),
                            Colors.transparent,
                            Colors.transparent,
                            Colors.white.withAlpha(isDark ? 4 : 24),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Theme(
                  data: glassTheme,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Compact Apple / iOS Sheet Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 13, 12, 9),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Audio Quality',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: glassTheme.textTheme.titleMedium
                                        ?.copyWith(
                                      fontFamily: _kFontFamily,
                                      fontSize: 16.8,
                                      color: fg,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.35,
                                      shadows: textShadows,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    track != null
                                        ? '${context.musicTitle(track.title)} · ${context.musicArtist(track.artist)}'
                                        : 'Lossless, Hi-Res & streaming tiers',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: glassTheme.textTheme.bodySmall
                                        ?.copyWith(
                                      fontFamily: _kFontFamily,
                                      color: muted,
                                      fontSize: 11.6,
                                      fontWeight: FontWeight.w400,
                                      shadows: textShadows,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (canInspectOnline) ...[
                              const SizedBox(width: 6),
                              _FrostedCircleAction(
                                key: const Key('quality_picker_refresh_button'),
                                tooltip: 'Re-check available providers',
                                onTap: _loadingStreams
                                    ? null
                                    : () {
                                        HapticFeedback.selectionClick();
                                        unawaited(
                                          _inspectTrack(
                                            track,
                                            forceRefresh: true,
                                          ),
                                        );
                                      },
                                child: Icon(
                                  Icons.refresh_rounded,
                                  size: 16,
                                  color: _loadingStreams
                                      ? muted.withAlpha(110)
                                      : fg,
                                  shadows: textShadows,
                                ),
                              ),
                            ],
                            const SizedBox(width: 6),
                            _FrostedCircleAction(
                              key: const Key('quality_picker_close_button'),
                              tooltip: 'Close',
                              onTap: () => Navigator.of(context).pop(),
                              child: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: fg,
                                shadows: textShadows,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Compact Apple-style Scrollable Body (minimal scroll)
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          addRepaintBoundaries: true,
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                          physics: SkiftScrollPhysics.sheet,
                          children: [
                            // Compact Apple Music Active Format Strip
                            if (track != null) ...[
                              _LiveSignalCapsule(
                                activeStream: activeStream,
                                fallbackSourceLabel:
                                    playbackSnap.activeStreamSource,
                                fallbackNotice: fallbackNotice,
                                isSwitching: playbackSnap.isSwitchingQuality ||
                                    _loadingStreams,
                                hasOverride: pinned != null,
                                presetShort: fx.quality.shortLabel,
                                accent: sheetAccent,
                                ink: ink,
                                onResetOverride: () {
                                  HapticFeedback.selectionClick();
                                  unawaited(
                                    audioCtrl.clearTrackStreamOverride(),
                                  );
                                },
                              ),
                              const SizedBox(height: 11),
                            ],

                            // 1. Compact Inset-Grouped Streams + Extensions footer row
                            if (canInspectOnline) ...[
                              _IosSectionHeader(
                                label: 'Available streams',
                                trailing: _loadingStreams
                                    ? 'Probing…'
                                    : (formats.isNotEmpty
                                        ? '${formats.length} verified'
                                        : ''),
                                trailingAccent:
                                    _loadingStreams ? sheetAccent : null,
                                ink: ink,
                              ),
                              const SizedBox(height: 5),
                              RepaintBoundary(
                                child: _IosGlassGroup(
                                  key: const Key('quality_picker_streams_list'),
                                  ink: ink,
                                  child: Column(
                                    children: [
                                      if (_loadingStreams && formats.isEmpty)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 13,
                                            vertical: 11,
                                          ),
                                          child: Row(
                                            children: [
                                              SizedBox(
                                                width: 14,
                                                height: 14,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 1.9,
                                                  color: sheetAccent,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  'Checking lossless & streaming providers…',
                                                  style: context.text.bodySmall
                                                      ?.copyWith(
                                                    fontFamily: _kFontFamily,
                                                    fontSize: 12.0,
                                                    color: muted,
                                                    shadows: textShadows,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      else if (formats.isEmpty)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 13,
                                            vertical: 11,
                                          ),
                                          child: Text(
                                            'Unable to inspect streams right now. Tap refresh to retry.',
                                            style: context.text.bodySmall
                                                ?.copyWith(
                                              fontFamily: _kFontFamily,
                                              fontSize: 12.0,
                                              color: muted,
                                              shadows: textShadows,
                                            ),
                                          ),
                                        )
                                      else ...[
                                        if (_bundle != null &&
                                            _bundle!.losslessChecked &&
                                            !_bundle!.hasLossless)
                                          _UnavailableFlacRow(ink: ink),
                                        for (var i = 0;
                                            i < formats.length;
                                            i++) ...[
                                          if (i > 0 ||
                                              (_bundle != null &&
                                                  _bundle!.losslessChecked &&
                                                  !_bundle!.hasLossless))
                                            Divider(
                                              height: 0.5,
                                              thickness: 0.5,
                                              indent: 43,
                                              endIndent: 13,
                                              color: ink.divider,
                                            ),
                                          _StreamFormatRow(
                                            key: Key(
                                              'quality_stream_row_${formats[i].stableId}',
                                            ),
                                            stream: formats[i],
                                            accent: sheetAccent,
                                            isActive: activeStream != null &&
                                                (activeStream.stableId ==
                                                        formats[i].stableId ||
                                                    activeStream.url ==
                                                        formats[i].url),
                                            ink: ink,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              unawaited(
                                                audioCtrl.selectTrackStream(
                                                  formats[i],
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ],
                                      Divider(
                                        height: 0.5,
                                        thickness: 0.5,
                                        indent: 13,
                                        endIndent: 13,
                                        color: ink.divider,
                                      ),
                                      _AddProviderExtensionsRow(
                                        key: const Key(
                                          'quality_add_extensions_button',
                                        ),
                                        savedCount: ref
                                            .watch(
                                              audioProviderExtensionsProvider,
                                            )
                                            .enabledCount,
                                        accent: sheetAccent,
                                        ink: ink,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          final nav = Navigator.of(
                                            context,
                                            rootNavigator: true,
                                          );
                                          Navigator.of(context).pop();
                                          unawaited(
                                            nav.push<void>(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    const AudioProviderExtensionsPage(),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],

                            // 2. Compact 2-Column Apple Control Center Quality Grid
                            _IosSectionHeader(
                              label: 'Streaming quality',
                              trailing: 'Auto-switches',
                              ink: ink,
                            ),
                            const SizedBox(height: 5),
                            RepaintBoundary(
                              child: LayoutBuilder(
                                key: const Key('quality_picker_presets_list'),
                                builder: (context, constraints) {
                                  const spacing = 7.0;
                                  final tileW =
                                      (constraints.maxWidth - spacing) * 0.5;
                                  const items = StreamQuality.values;
                                  return Wrap(
                                    spacing: spacing,
                                    runSpacing: spacing,
                                    children: [
                                      for (var i = 0; i < items.length; i++)
                                        SizedBox(
                                          width: (items.length.isOdd &&
                                                  i == items.length - 1)
                                              ? constraints.maxWidth
                                              : tileW,
                                          child: _IosQualityPresetTile(
                                            key: Key(
                                              'quality_preset_${items[i].apiValue}',
                                            ),
                                            preset: items[i],
                                            selected: fx.quality == items[i],
                                            accent: items[i].wantsLossless
                                                ? _kChampagne
                                                : sheetAccent,
                                            ink: ink,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              ref
                                                  .read(
                                                    audioFxProvider.notifier,
                                                  )
                                                  .setQuality(items[i]);
                                            },
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 12),

                            // 3. Compact 2-Column Spatial Audio Glass Grid
                            RepaintBoundary(
                              child: SpatialAudioServicesSection(
                                selectedService: fx.spatialAudioService,
                                capabilities: capabilities,
                                onLiquidGlass: true,
                                onSelected: fxCtrl.setSpatialAudioService,
                                onOpenSystemSpatialSettings: () async {
                                  await SkiftSoundLabDsp()
                                      .openSystemSpatialSettings();
                                  ref.invalidate(
                                    audioServiceCapabilitiesProvider,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ],
      ),
    ),
  ),
  ),
  );
  }
}

/// Apple iOS inset-grouped translucent glass platter.
class _IosGlassGroup extends StatelessWidget {
  const _IosGlassGroup({
    required this.ink,
    required this.child,
    super.key,
  });

  final _QualityGlassInk ink;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ink.cardBg,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: ink.cardBorder,
          width: 0.55,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16.4),
        child: child,
      ),
    );
  }
}

class _AddProviderExtensionsRow extends StatelessWidget {
  const _AddProviderExtensionsRow({
    required this.savedCount,
    required this.accent,
    required this.ink,
    required this.onTap,
    super.key,
  });

  final int savedCount;
  final Color accent;
  final _QualityGlassInk ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Center(
                  child: Icon(
                    Icons.extension_rounded,
                    size: 16.5,
                    color: ink.isDark ? accent : ink.fg,
                    shadows: ink.shadows,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Provider Extensions',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontFamily: _kFontFamily,
                    fontSize: 12.6,
                    fontWeight: FontWeight.w500,
                    color: ink.fg,
                    shadows: ink.shadows,
                  ),
                ),
              ),
              if (savedCount > 0) ...[
                const SizedBox(width: 6),
                Text(
                  '$savedCount',
                  style: context.text.bodySmall?.copyWith(
                    fontFamily: _kFontFamily,
                    color: ink.muted,
                    fontSize: 12.0,
                    fontWeight: FontWeight.w500,
                    shadows: ink.shadows,
                  ),
                ),
              ],
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: ink.muted.withAlpha(ink.isDark ? 175 : 165),
                shadows: ink.shadows,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IosSectionHeader extends StatelessWidget {
  const _IosSectionHeader({
    required this.label,
    required this.trailing,
    required this.ink,
    this.trailingAccent,
  });

  final String label;
  final String trailing;
  final _QualityGlassInk ink;
  final Color? trailingAccent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontFamily: _kFontFamily,
                color: ink.muted,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
                shadows: ink.shadows,
              ),
            ),
          ),
          if (trailing.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              trailing,
              style: context.text.labelSmall?.copyWith(
                fontFamily: _kFontFamily,
                color: trailingAccent ?? ink.muted,
                fontSize: 11.2,
                fontWeight: FontWeight.w500,
                shadows: ink.shadows,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FrostedCircleAction extends StatelessWidget {
  const _FrostedCircleAction({
    required this.tooltip,
    required this.onTap,
    required this.child,
    super.key,
  });

  final String tooltip;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: MinxM3eSpringTap(
        semanticLabel: tooltip,
        enabled: onTap != null,
        pressedScale: 0.90,
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark
                ? Colors.white.withAlpha(32)
                : Colors.black.withAlpha(12),
            border: Border.all(
              color: Colors.white.withAlpha(isDark ? 56 : 185),
              width: 0.55,
            ),
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}

/// Compact Apple Music-inspired active audio format strip.
class _LiveSignalCapsule extends StatelessWidget {
  const _LiveSignalCapsule({
    required this.activeStream,
    required this.fallbackSourceLabel,
    required this.fallbackNotice,
    required this.isSwitching,
    required this.hasOverride,
    required this.presetShort,
    required this.accent,
    required this.ink,
    required this.onResetOverride,
  });

  final ResolvedAudioStream? activeStream;
  final String? fallbackSourceLabel;
  final String fallbackNotice;
  final bool isSwitching;
  final bool hasOverride;
  final String presetShort;
  final Color accent;
  final _QualityGlassInk ink;
  final VoidCallback onResetOverride;

  @override
  Widget build(BuildContext context) {
    final isDark = ink.isDark;
    final stream = activeStream;
    final isSpatial = stream?.isSpatial == true;
    final isHiRes = stream?.isHiRes == true;
    final isLossless =
        stream != null && (stream.isLossless || stream.isHiRes);
    final statusColor = isSwitching
        ? accent
        : (isSpatial
            ? _kChampagne
            : (isLossless ? _kEmerald : accent));
    final tierTitle = isSwitching
        ? 'Switching Quality…'
        : isSpatial
            ? (stream?.spatialFormat == 'AC-4'
                ? 'Dolby AC-4'
                : 'Dolby Atmos')
            : isHiRes
                ? 'Hi-Res Lossless'
                : isLossless
                    ? 'Lossless'
                    : (stream != null && stream.bitrateKbps >= 256
                        ? 'High Quality'
                        : 'Active Stream');
    final specText = stream != null
        ? stream.specSummary
        : (fallbackSourceLabel != null && fallbackSourceLabel!.isNotEmpty
            ? fallbackSourceLabel!
            : (isSwitching ? 'Negotiating best stream…' : 'Ready'));
    final fileSizeLabel = stream?.formattedFileSize ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          key: const Key('quality_live_signal_capsule'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8.5),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      Colors.white.withAlpha(32),
                      Colors.white.withAlpha(14),
                    ]
                  : [
                      Colors.white.withAlpha(220),
                      Colors.white.withAlpha(182),
                    ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? ((isLossless || isSpatial)
                      ? statusColor.withAlpha(112)
                      : Colors.white.withAlpha(50))
                  : Colors.white.withAlpha(244),
              width: 0.6,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor.withAlpha(isDark ? 36 : 24),
                  border: Border.all(
                    color: statusColor.withAlpha(isDark ? 96 : 72),
                    width: 0.55,
                  ),
                ),
                child: Center(
                  child: isSwitching
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.9,
                            color: statusColor,
                          ),
                        )
                      : Icon(
                          isSpatial
                              ? Icons.surround_sound_rounded
                              : (isLossless
                                  ? Icons.graphic_eq_rounded
                                  : Icons.audiotrack_rounded),
                          size: 16,
                          color: isDark ? statusColor : ink.fg,
                          shadows: ink.shadows,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tierTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontFamily: _kFontFamily,
                        color: ink.fg,
                        fontSize: 13.2,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        shadows: ink.shadows,
                      ),
                    ),
                    Text(
                      specText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        fontFamily: _kFontFamily,
                        color: ink.muted,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [ui.FontFeature.tabularFigures()],
                        shadows: ink.shadows,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasOverride) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onResetOverride,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: ink.pillBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: ink.pillBorder,
                        width: 0.55,
                      ),
                    ),
                    child: Text(
                      'Reset',
                      style: context.text.labelSmall?.copyWith(
                        fontFamily: _kFontFamily,
                        color: ink.fg,
                        fontSize: 10.6,
                        fontWeight: FontWeight.w600,
                        shadows: ink.shadows,
                      ),
                    ),
                  ),
                ),
              ] else if (stream != null) ...[
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StreamProviderBadgeIcon(
                      providerId: stream.resolvedProviderId,
                      size: 17.5,
                    ),
                    if (fileSizeLabel.isNotEmpty) ...[
                      const SizedBox(width: 5),
                      Text(
                        fileSizeLabel,
                        style: context.text.labelSmall?.copyWith(
                          fontFamily: _kFontFamily,
                          color: ink.muted,
                          fontSize: 10.6,
                          fontWeight: FontWeight.w500,
                          fontFeatures: const [ui.FontFeature.tabularFigures()],
                          shadows: ink.shadows,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
        if (fallbackNotice.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(
              fallbackNotice,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                fontFamily: _kFontFamily,
                color: ink.muted.withAlpha(isDark ? 190 : 196),
                fontSize: 10.8,
                shadows: ink.shadows,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _UnavailableFlacRow extends StatelessWidget {
  const _UnavailableFlacRow({required this.ink});

  final _QualityGlassInk ink;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8.5),
      child: Opacity(
        opacity: 0.56,
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: Center(
                child: Icon(
                  Icons.graphic_eq_rounded,
                  size: 16,
                  color: ink.muted,
                  shadows: ink.shadows,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Lossless FLAC',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  fontFamily: _kFontFamily,
                  color: ink.fg,
                  fontSize: 12.6,
                  fontWeight: FontWeight.w500,
                  shadows: ink.shadows,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Unavailable',
              style: context.text.labelSmall?.copyWith(
                fontFamily: _kFontFamily,
                color: ink.muted,
                fontSize: 11.0,
                shadows: ink.shadows,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact single-line Apple iOS stream row: left-aligned provider icon, crisp
/// format spec, quiet file size, and trailing iOS checkmark when active.
class _StreamFormatRow extends StatelessWidget {
  const _StreamFormatRow({
    required this.stream,
    required this.accent,
    required this.isActive,
    required this.ink,
    required this.onTap,
    super.key,
  });

  final ResolvedAudioStream stream;
  final Color accent;
  final bool isActive;
  final _QualityGlassInk ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = ink.isDark;
    final primaryMetrics = stream.detailMetricsLine.isNotEmpty
        ? stream.detailMetricsLine
        : stream.specSummary;
    final titleLine = '${stream.compactBadge} · $primaryMetrics';
    final sizeOrContainer = stream.formattedFileSize.isNotEmpty
        ? stream.formattedFileSize
        : (!stream.isLossless ? stream.resolvedContainer : '');

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          color: isActive
              ? (isDark ? Colors.white.withAlpha(22) : Colors.black.withAlpha(10))
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8.5),
          child: Row(
            children: [
              _StreamProviderBadgeIcon(
                key: Key('quality_stream_source_${stream.stableId}'),
                providerId: stream.resolvedProviderId,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titleLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontFamily: _kFontFamily,
                    color: ink.fg,
                    fontSize: 12.6,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -0.1,
                    fontFeatures: const [ui.FontFeature.tabularFigures()],
                    shadows: ink.shadows,
                  ),
                ),
              ),
              if (sizeOrContainer.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  sizeOrContainer,
                  style: context.text.labelSmall?.copyWith(
                    fontFamily: _kFontFamily,
                    color: ink.muted,
                    fontSize: 11.0,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [ui.FontFeature.tabularFigures()],
                    shadows: ink.shadows,
                  ),
                ),
              ],
              const SizedBox(width: 8),
              SizedBox(
                width: 17,
                height: 17,
                child: isActive
                    ? Icon(
                        Icons.check_rounded,
                        size: 17,
                        color: isDark ? accent : ink.fg,
                        shadows: ink.shadows,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact Apple Control Center-style Liquid Glass quality preset tile.
class _IosQualityPresetTile extends StatelessWidget {
  const _IosQualityPresetTile({
    required this.preset,
    required this.selected,
    required this.accent,
    required this.ink,
    required this.onTap,
    super.key,
  });

  final StreamQuality preset;
  final bool selected;
  final Color accent;
  final _QualityGlassInk ink;
  final VoidCallback onTap;

  String get _cleanTitle => switch (preset) {
        StreamQuality.auto => 'Auto',
        StreamQuality.hires => 'Hi-Res Lossless',
        StreamQuality.lossless => 'Lossless',
        StreamQuality.hq320 => '320k HQ',
        StreamQuality.opus => 'High Quality',
        StreamQuality.medium => 'Medium',
        StreamQuality.low => 'Data Saver',
      };

  @override
  Widget build(BuildContext context) {
    final isDark = ink.isDark;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 11.5, vertical: 8.5),
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? accent.withAlpha(46) : accent.withAlpha(30))
                : ink.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? accent.withAlpha(isDark ? 185 : 165)
                  : ink.cardBorder,
              width: selected ? 0.95 : 0.55,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _cleanTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        fontFamily: _kFontFamily,
                        fontSize: 12.6,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        letterSpacing: -0.15,
                        color: ink.fg,
                        shadows: ink.shadows,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      preset.specLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall?.copyWith(
                        fontFamily: _kFontFamily,
                        color: selected
                            ? (isDark ? accent : ink.fg)
                            : ink.muted,
                        fontSize: 10.2,
                        fontWeight: FontWeight.w400,
                        fontFeatures: const [ui.FontFeature.tabularFigures()],
                        shadows: ink.shadows,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.check_rounded,
                  size: 16.5,
                  color: isDark ? accent : ink.fg,
                  shadows: ink.shadows,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Official brand SVG icon badge for every audio stream provider shown in
/// Audio Quality (Tidal, Monochrome, Qobuz/Arcod, Kuwo, JioSaavn, SoundCloud,
/// and YouTube Music).
class _StreamProviderBadgeIcon extends StatelessWidget {
  const _StreamProviderBadgeIcon({
    required this.providerId,
    this.size = 18,
    super.key,
  });

  final String providerId;
  final double size;

  static const String _tidalSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <rect x="1.5" y="1.5" width="45" height="45" rx="12" fill="#0B0C10" stroke="#FFFFFF" stroke-opacity="0.24" stroke-width="1.5"/>
  <path d="M13 15.6L18.4 21L13 26.4L7.6 21Z" fill="#FFFFFF"/>
  <path d="M24 15.6L29.4 21L24 26.4L18.6 21Z" fill="#FFFFFF"/>
  <path d="M35 15.6L40.4 21L35 26.4L29.6 21Z" fill="#FFFFFF"/>
  <path d="M24 26.6L29.4 32L24 37.4L18.6 32Z" fill="#FFFFFF"/>
</svg>''';

  static const String _monochromeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="22.5" fill="#101217" stroke="#FFFFFF" stroke-opacity="0.28" stroke-width="1.5"/>
  <path d="M24 2A22 22 0 0 1 24 46V2Z" fill="#F5F6F8"/>
  <circle cx="24" cy="24" r="7.5" fill="#101217" stroke="#F5F6F8" stroke-width="2.2"/>
  <circle cx="24" cy="24" r="2.6" fill="#F5F6F8"/>
</svg>''';

  static const String _qobuzSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="22.5" fill="#161B26" stroke="#4D8DFF" stroke-opacity="0.55" stroke-width="1.5"/>
  <circle cx="23.5" cy="23.5" r="11.5" stroke="#FFFFFF" stroke-width="3.4"/>
  <circle cx="23.5" cy="23.5" r="3.2" fill="#4D8DFF"/>
  <path d="M29.8 29.8L36.2 36.2" stroke="#FFFFFF" stroke-width="3.6" stroke-linecap="round"/>
</svg>''';

  static const String _kuwoSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#FFB800"/>
  <path d="M16 14V34M16 24L27.5 14.5M20.5 21.5L31.5 34" stroke="#FFFFFF" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="33" cy="16" r="2.6" fill="#FFFFFF"/>
</svg>''';

  static const String _jioSaavnSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#2BC5B4"/>
  <path d="M31.5 16.5C29.6 14.5 26.6 13.8 23.6 14.5C19.5 15.4 17.5 18.7 19.2 21.2C20.9 23.6 26.2 23.6 28.4 26.2C30.4 28.6 28.6 32.5 24.4 33.4C21.2 34.1 18.0 33.1 16.2 31.0" stroke="#FFFFFF" stroke-width="3.8" stroke-linecap="round"/>
</svg>''';

  static const String _addonSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <rect x="1.5" y="1.5" width="45" height="45" rx="12" fill="#171A23" stroke="#EBDDC3" stroke-opacity="0.65" stroke-width="1.6"/>
  <path d="M18.5 24H29.5M14.5 29.5H19.5C22.5 29.5 24.5 27.2 24.5 24C24.5 20.8 22.5 18.5 19.5 18.5H14.5C11.5 18.5 9.5 20.8 9.5 24C9.5 27.2 11.5 29.5 14.5 29.5ZM33.5 18.5H28.5C25.5 18.5 23.5 20.8 23.5 24C23.5 27.2 25.5 29.5 28.5 29.5H33.5C36.5 29.5 38.5 27.2 38.5 24C38.5 20.8 36.5 18.5 33.5 18.5Z" stroke="#EBDDC3" stroke-width="2.6" stroke-linecap="round"/>
</svg>''';

  String get _semanticLabel {
    if (providerId.startsWith('addon:')) {
      return providerId.substring('addon:'.length);
    }
    return switch (providerId) {
      'tidal' => 'Tidal',
      'monochrome' => 'Monochrome',
      'arcod' => 'Qobuz',
      'kuwo' => 'Kuwo Music',
      'jiosaavn' => 'JioSaavn',
      'soundcloud' => 'SoundCloud',
      _ => 'YouTube Music',
    };
  }

  @override
  Widget build(BuildContext context) {
    final Widget icon = providerId.startsWith('addon:')
        ? SvgPicture.string(
            _addonSvg,
            width: size,
            height: size,
            fit: BoxFit.contain,
          )
        : switch (providerId) {
      'tidal' => SvgPicture.string(
          _tidalSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'monochrome' => SvgPicture.string(
          _monochromeSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'arcod' => SvgPicture.string(
          _qobuzSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'kuwo' => SvgPicture.string(
          _kuwoSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'jiosaavn' => SvgPicture.string(
          _jioSaavnSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'soundcloud' => buildInlineOrAssetSvg(
          'assets/icons/soundcloud.svg',
          size: size,
        ),
      _ => buildInlineOrAssetSvg(
          'assets/icons/yt_music.svg',
          size: size,
        ),
    };

    return Tooltip(
      message: _semanticLabel,
      child: Semantics(
        label: _semanticLabel,
        image: true,
        child: SizedBox(
          width: size,
          height: size,
          child: icon,
        ),
      ),
    );
  }
}
