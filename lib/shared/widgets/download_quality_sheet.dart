import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/downloads/music_download_controller.dart';
import '../../core/models/media_track.dart';
import '../../core/network/resolved_audio_stream.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';
import 'inline_svg_icons.dart';
import 'skift_floating_more_modal.dart';

const String _kFontFamily = 'Urbanist';
const Color _kChampagne = Color(0xFFEBDDC3);
const Color _kEmerald = Color(0xFF4ADE80);

/// Floating frosted-glass **Download Quality** modal matching
/// [FxConsoleFloatingModal] (Sound Presets & FX) in shell optics, dimensions,
/// centered header with circular glass action pill, soft frosted cards, and
/// seamless edge-to-edge `Done` footer bar.
///
/// Displays every verified downloadable audio quality for a track across
/// lossless FLAC providers (QB, TD, MC, KW), JioSaavn 320k HQ AAC, and
/// YouTube Music (Opus / AAC). Resolves to the [ResolvedAudioStream] chosen
/// by the user, or `null` if dismissed without choosing.
class DownloadQualitySheet extends ConsumerStatefulWidget {
  const DownloadQualitySheet({
    required this.track,
    super.key,
  });

  final MediaTrack track;

  static Future<ResolvedAudioStream?> show(
    BuildContext context, {
    required MediaTrack track,
  }) {
    return showSkiftGlassFeatureModal<ResolvedAudioStream>(
      context,
      barrierLabel: 'Dismiss Download Quality',
      builder: (_) => DownloadQualitySheet(track: track),
    );
  }

  @override
  ConsumerState<DownloadQualitySheet> createState() =>
      _DownloadQualitySheetState();
}

class _DownloadQualitySheetState extends ConsumerState<DownloadQualitySheet> {
  DownloadQualityOptions? _options;
  bool _loading = true;
  int _inspectSeq = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_inspect(forceRefresh: false));
  }

  Future<void> _inspect({required bool forceRefresh}) async {
    final seq = ++_inspectSeq;
    setState(() => _loading = true);
    try {
      final options = await ref
          .read(musicDownloadProvider.notifier)
          .inspectDownloadableStreams(
            widget.track,
            forceRefresh: forceRefresh,
            onPartial: (partial) {
              if (!mounted || seq != _inspectSeq) return;
              setState(() => _options = partial);
            },
          );
      if (!mounted || seq != _inspectSeq) return;
      setState(() {
        _options = options;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _inspectSeq) return;
      setState(() => _loading = false);
    }
  }

  Color _tagColorFor(
    ResolvedAudioStream stream,
    SkiftThemeTokens tokens,
    bool isDark,
    Color muted,
  ) {
    if (stream.isHiRes) {
      return isDark ? tokens.sunnyYellow : const Color(0xFF9A6B00);
    }
    if (stream.isLossless) {
      return isDark ? SkiftPalette.wordmarkLilac : const Color(0xFF6B4CB8);
    }
    if (stream.resolvedProviderId == 'jiosaavn') {
      return isDark ? SkiftPalette.iceCyan : const Color(0xFF0E7490);
    }
    return muted;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final cardBg = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    final cardBorder =
        isDark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(16);
    final pillBg =
        isDark ? Colors.white.withAlpha(15) : Colors.black.withAlpha(9);
    final pillBorder =
        isDark ? Colors.white.withAlpha(28) : Colors.black.withAlpha(16);
    final accent = isDark ? _kChampagne : tokens.accent;

    final downloadState = ref.watch(musicDownloadProvider);
    final existingRecord = downloadState.recordFor(widget.track);
    final options = _options;
    final formats = options?.formats ?? const <ResolvedAudioStream>[];
    final lossless = options?.losslessFormats ?? const <ResolvedAudioStream>[];
    final hq320 = options?.hq320Formats ?? const <ResolvedAudioStream>[];
    final youtube = options?.youtubeFormats ?? const <ResolvedAudioStream>[];

    return SkiftGlassFeatureModal(
      key: const Key('download_quality_sheet'),
      title: 'Download Quality',
      subtitle: '${context.musicTitle(widget.track.title)} · ${context.musicArtist(widget.track.artist)}',
      doneLabel: 'Done',
      doneButtonKey: const Key('download_quality_close_button'),
      headerTrailing: _GlassHeaderRefreshButton(
        loading: _loading,
        fg: fg,
        muted: muted,
        pillBg: pillBg,
        pillBorder: pillBorder,
        onTap: () {
          HapticFeedback.selectionClick();
          unawaited(_inspect(forceRefresh: true));
        },
      ),
      children: [
        if (existingRecord != null) ...[
          Container(
            key: const Key('download_quality_existing_banner'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? _kEmerald.withAlpha(84) : cardBorder,
                width: 0.65,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _kEmerald.withAlpha(isDark ? 32 : 22),
                    border: Border.all(
                      color: _kEmerald.withAlpha(isDark ? 88 : 68),
                      width: 0.6,
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: isDark ? _kEmerald : fg,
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
                        'Saved Locally',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall?.copyWith(
                          fontFamily: _kFontFamily,
                          color: fg,
                          fontSize: 13.0,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Text(
                        '${existingRecord.compactSubtitle} · pick another quality to replace',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          fontFamily: _kFontFamily,
                          color: muted,
                          fontSize: 11.0,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        if (_loading && formats.isEmpty)
          _GlassListCard(
            key: const Key('download_quality_loading'),
            cardBg: cardBg,
            cardBorder: cardBorder,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Row(
                children: [
                  SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.9,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Checking QB, TD, MC, KW, JS & YouTube…',
                      style: context.text.bodySmall?.copyWith(
                        fontFamily: _kFontFamily,
                        color: muted,
                        fontSize: 11.8,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (formats.isEmpty)
          _GlassListCard(
            key: const Key('download_quality_empty'),
            cardBg: cardBg,
            cardBorder: cardBorder,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Text(
                'No downloadable audio streams found right now. Tap refresh to retry.',
                style: context.text.bodySmall?.copyWith(
                  fontFamily: _kFontFamily,
                  color: muted,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          )
        else ...[
          // 1. Lossless / Hi-Res FLAC section
          _DownloadSectionHeader(
            title: 'LOSSLESS & HI-RES (FLAC)',
            trailing: lossless.isNotEmpty
                ? 'FREE · ${lossless.length} available'
                : (_loading && !(options?.losslessChecked ?? false))
                    ? 'Checking…'
                    : 'Unavailable',
            muted: muted,
            trailingColor: lossless.isNotEmpty
                ? (isDark ? accent : fg)
                : muted,
          ),
          const SizedBox(height: 6),
          _GlassListCard(
            key: const Key('download_quality_lossless_list'),
            cardBg: cardBg,
            cardBorder: cardBorder,
            child: Column(
              children: [
                if (lossless.isEmpty &&
                    _loading &&
                    !(options?.losslessChecked ?? false))
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Checking QB, TD, MC, KW & JS in background…',
                            style: context.text.bodySmall?.copyWith(
                              fontFamily: _kFontFamily,
                              color: muted,
                              fontSize: 11.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (lossless.isEmpty)
                  _UnavailableLosslessRow(
                    muted: muted,
                    isDark: isDark,
                  )
                else
                  for (var i = 0; i < lossless.length; i++) ...[
                    if (i > 0)
                      Divider(height: 0.65, thickness: 0.65, color: line),
                    _DownloadFormatRow(
                      key: Key(
                        'download_quality_option_${lossless[i].stableId}',
                      ),
                      stream: lossless[i],
                      tagColor: _tagColorFor(lossless[i], tokens, isDark, muted),
                      fg: fg,
                      muted: muted,
                      pillBg: pillBg,
                      pillBorder: pillBorder,
                      isDark: isDark,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).pop(lossless[i]);
                      },
                    ),
                  ],
              ],
            ),
          ),

          // 2. 320k Studio HQ section (JioSaavn)
          if (hq320.isNotEmpty) ...[
            const SizedBox(height: 12),
            _DownloadSectionHeader(
              title: '320 KBPS STUDIO HQ',
              trailing: 'FREE · ${hq320.length} available',
              muted: muted,
              trailingColor: isDark
                  ? SkiftPalette.iceCyan
                  : const Color(0xFF0E7490),
            ),
            const SizedBox(height: 6),
            _GlassListCard(
              key: const Key('download_quality_hq320_list'),
              cardBg: cardBg,
              cardBorder: cardBorder,
              child: Column(
                children: [
                  for (var i = 0; i < hq320.length; i++) ...[
                    if (i > 0)
                      Divider(height: 0.65, thickness: 0.65, color: line),
                    _DownloadFormatRow(
                      key: Key(
                        'download_quality_option_${hq320[i].stableId}',
                      ),
                      stream: hq320[i],
                      tagColor: _tagColorFor(hq320[i], tokens, isDark, muted),
                      fg: fg,
                      muted: muted,
                      pillBg: pillBg,
                      pillBorder: pillBorder,
                      isDark: isDark,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).pop(hq320[i]);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],

          // 3. YouTube Music Opus / AAC section
          if (youtube.isNotEmpty) ...[
            const SizedBox(height: 12),
            _DownloadSectionHeader(
              title: 'YOUTUBE MUSIC (OPUS / AAC)',
              trailing: 'FREE · ${youtube.length} verified',
              muted: muted,
              trailingColor: muted,
            ),
            const SizedBox(height: 6),
            _GlassListCard(
              key: const Key('download_quality_youtube_list'),
              cardBg: cardBg,
              cardBorder: cardBorder,
              child: Column(
                children: [
                  for (var i = 0; i < youtube.length; i++) ...[
                    if (i > 0)
                      Divider(height: 0.65, thickness: 0.65, color: line),
                    _DownloadFormatRow(
                      key: Key(
                        'download_quality_option_${youtube[i].stableId}',
                      ),
                      stream: youtube[i],
                      tagColor: _tagColorFor(youtube[i], tokens, isDark, muted),
                      fg: fg,
                      muted: muted,
                      pillBg: pillBg,
                      pillBorder: pillBorder,
                      isDark: isDark,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).pop(youtube[i]);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],

        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Lossless FLAC files are downloaded directly from verified sources (QB, KW, TD, MC) with header validation. Larger FLAC files require more storage than Opus or AAC.',
            style: context.text.bodySmall?.copyWith(
              fontFamily: _kFontFamily,
              color: muted,
              fontSize: 11.0,
              height: 1.42,
            ),
          ),
        ),
      ],
    );
  }
}

class _GlassHeaderRefreshButton extends StatelessWidget {
  const _GlassHeaderRefreshButton({
    required this.loading,
    required this.fg,
    required this.muted,
    required this.pillBg,
    required this.pillBorder,
    required this.onTap,
  });

  final bool loading;
  final Color fg;
  final Color muted;
  final Color pillBg;
  final Color pillBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Re-check available providers',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('download_quality_refresh_button'),
          customBorder: const CircleBorder(),
          splashColor: fg.withAlpha(20),
          onTap: loading ? null : onTap,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: pillBg,
              border: Border.all(color: pillBorder, width: 0.65),
            ),
            child: Center(
              child: Icon(
                Icons.refresh_rounded,
                size: 16,
                color: loading ? muted.withAlpha(110) : fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassListCard extends StatelessWidget {
  const _GlassListCard({
    required this.cardBg,
    required this.cardBorder,
    required this.child,
    super.key,
  });

  final Color cardBg;
  final Color cardBorder;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cardBorder, width: 0.65),
      ),
      child: child,
    );
  }
}

class _DownloadSectionHeader extends StatelessWidget {
  const _DownloadSectionHeader({
    required this.title,
    required this.trailing,
    required this.muted,
    required this.trailingColor,
  });

  final String title;
  final String trailing;
  final Color muted;
  final Color trailingColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontFamily: _kFontFamily,
                color: muted,
                fontSize: 11.0,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.45,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trailing,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelSmall?.copyWith(
              fontFamily: _kFontFamily,
              color: trailingColor,
              fontSize: 11.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnavailableLosslessRow extends StatelessWidget {
  const _UnavailableLosslessRow({
    required this.muted,
    required this.isDark,
  });

  final Color muted;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final badgeColor =
        isDark ? SkiftPalette.wordmarkLilac : const Color(0xFF6B4CB8);
    return Padding(
      key: const Key('download_quality_no_flac'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11.5),
      child: Opacity(
        opacity: 0.62,
        child: Row(
          children: [
            buildInlineOrAssetSvg(
              'assets/icons/jigg_quality.svg',
              size: 16,
              colorFilter: ColorFilter.mode(
                muted.withAlpha(165),
                BlendMode.srcIn,
              ),
            ),
            const SizedBox(width: 8),
            _DownloadCodecBadge(
              label: 'FLAC',
              color: badgeColor,
              isDark: isDark,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'Lossless FLAC not matched on QB / TD / MC / KW',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  fontFamily: _kFontFamily,
                  color: muted,
                  fontSize: 11.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadFormatRow extends StatelessWidget {
  const _DownloadFormatRow({
    required this.stream,
    required this.tagColor,
    required this.fg,
    required this.muted,
    required this.pillBg,
    required this.pillBorder,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final ResolvedAudioStream stream;
  final Color tagColor;
  final Color fg;
  final Color muted;
  final Color pillBg;
  final Color pillBorder;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final metaBits = <String>[];
    if (stream.resolvedContainer.isNotEmpty) {
      metaBits.add(stream.resolvedContainer);
    }
    if (stream.formattedFileSize.isNotEmpty) {
      metaBits.add(stream.formattedFileSize);
    }
    final metaLine = metaBits.join(' · ');

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        splashColor: fg.withAlpha(18),
        highlightColor: fg.withAlpha(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          child: Row(
            children: [
              _DownloadCodecBadge(
                label: stream.compactBadge,
                color: tagColor,
                isDark: isDark,
              ),
              const SizedBox(width: 9.5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      stream.detailMetricsLine.isNotEmpty
                          ? stream.detailMetricsLine
                          : stream.specSummary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        fontFamily: _kFontFamily,
                        color: fg,
                        fontSize: 12.4,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.15,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      metaLine.isNotEmpty
                          ? '${stream.shortProviderName} · $metaLine'
                          : stream.shortProviderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall?.copyWith(
                        fontFamily: _kFontFamily,
                        color: stream.isNonYoutubeProvider ? tagColor : muted,
                        fontSize: 10.6,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: pillBg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: stream.isNonYoutubeProvider
                        ? tagColor.withAlpha(isDark ? 98 : 88)
                        : pillBorder,
                    width: 0.65,
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.download_rounded,
                    size: 16,
                    color: stream.isNonYoutubeProvider ? tagColor : fg,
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

class _DownloadCodecBadge extends StatelessWidget {
  const _DownloadCodecBadge({
    required this.label,
    required this.color,
    required this.isDark,
  });

  final String label;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 50),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(isDark ? 34 : 24),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: color.withAlpha(isDark ? 98 : 85),
          width: 0.65,
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontFamily: _kFontFamily,
          color: color,
          fontSize: 9.2,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.25,
        ),
      ),
    );
  }
}
