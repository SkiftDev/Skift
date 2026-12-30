import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/downloads/music_download_controller.dart';
import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/share/music_share_service.dart';
import '../../core/theme/skift_theme.dart';
import 'download_quality_sheet.dart';
import 'tyfs_icons.dart';

/// Shows a subtle floating feedback banner if a [ScaffoldMessenger] is mounted.
void showTrackActionFeedback(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null ||
      Scaffold.maybeOf(context) == null ||
      message.trim().isEmpty) {
    return;
  }
  final tokens = context.tokens;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        backgroundColor: isError ? tokens.danger : tokens.surfaceHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isError ? tokens.danger : tokens.border,
          ),
        ),
        content: Text(
          message,
          style: context.text.bodySmall?.copyWith(
            color: isError ? Colors.white : tokens.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
}

/// Opens [DownloadQualitySheet] for [track] so the user can choose among
/// verified available audio qualities (Qobuz/Tidal/Monochrome/Kuwo FLAC,
/// JioSaavn 320k AAC, YouTube Opus/AAC) and starts downloading the chosen stream.
Future<void> promptDownloadWithQualityPicker(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track, {
  bool replaceExisting = false,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final dlCtrl = ref.read(musicDownloadProvider.notifier);
  final selectedStream = await DownloadQualitySheet.show(
    context,
    track: track,
  );
  if (selectedStream == null) return;

  final res = await dlCtrl.downloadTrack(
    track,
    selectedStream: selectedStream,
    replaceExisting: replaceExisting,
  );
  if (res.cancelled) return;
  if (context.mounted) {
    showTrackActionFeedback(
      context,
      res.message,
      isError: !res.success,
    );
  } else if (messenger != null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          content: Text(res.message),
        ),
      );
  }
}

/// High-visibility, smoothly animated downloading indicator.
///
/// Always renders a clear circular backdrop, full 360° track ring, and an
/// animated downward-bobbing download arrow so downloads are unmistakable even
/// at 0% / while resolving. Spins a luminous sweep arc while starting
/// (`progress == null` or `<= 1.5%`) and transitions smoothly into a rounded
/// determinate progress ring (with an 8% minimum visible arc floor).
class AnimatedDownloadingIcon extends StatefulWidget {
  const AnimatedDownloadingIcon({
    this.progress,
    this.color,
    this.size = 22.0,
    this.strokeWidth = 2.2,
    this.reduceMotion = false,
    super.key,
  });

  final double? progress;
  final Color? color;
  final double size;
  final double strokeWidth;
  final bool reduceMotion;

  @override
  State<AnimatedDownloadingIcon> createState() =>
      _AnimatedDownloadingIconState();
}

class _AnimatedDownloadingIconState extends State<AnimatedDownloadingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    if (!widget.reduceMotion) {
      _ctrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedDownloadingIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reduceMotion != widget.reduceMotion) {
      if (widget.reduceMotion) {
        _ctrl.stop();
        _ctrl.value = 0.0;
      } else {
        _ctrl.repeat();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor = widget.color ?? context.tokens.accent;

    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            return CustomPaint(
              painter: _AnimatedDownloadingIconPainter(
                phase: widget.reduceMotion ? 0.0 : _ctrl.value,
                progress: widget.progress,
                color: effectiveColor,
                isDark: isDark,
                strokeWidth: widget.strokeWidth,
                reduceMotion: widget.reduceMotion,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AnimatedDownloadingIconPainter extends CustomPainter {
  const _AnimatedDownloadingIconPainter({
    required this.phase,
    required this.progress,
    required this.color,
    required this.isDark,
    required this.strokeWidth,
    required this.reduceMotion,
  });

  final double phase;
  final double? progress;
  final Color color;
  final bool isDark;
  final double strokeWidth;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 1.0) return;

    // 1. Subtle tinted disc so the icon is crisp even before bytes arrive
    final pulse = reduceMotion
        ? 0.0
        : (0.5 + 0.5 * math.sin(phase * math.pi * 2));
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withAlpha(
          ((isDark ? 34 : 22) + (pulse * 16)).round().clamp(0, 255),
        )
        ..style = PaintingStyle.fill,
    );

    // 2. Always-visible 360° background ring track
    final trackPaint = Paint()
      ..color = color.withAlpha(isDark ? 88 : 66)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    // 3. Active ring: spinning sweep arc while starting, determinate arc once flowing
    final rect = Rect.fromCircle(center: center, radius: radius);
    final p = progress;
    final isStarting = p == null || p <= 0.015;
    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    if (isStarting) {
      final startAngle = -math.pi / 2 + (phase * math.pi * 2);
      const sweepAngle = math.pi * 0.72;
      canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);
    } else {
      final clamped = p.clamp(0.08, 1.0);
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * clamped,
        false,
        arcPaint,
      );
    }

    // 4. Smoothly bobbing downward download arrow inside the ring
    final bob = reduceMotion
        ? 0.0
        : math.sin(phase * math.pi * 2) * (size.height * 0.085);
    final arrowStroke = (size.width * 0.095).clamp(1.4, 2.2);
    final arrowPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = arrowStroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final halfStem = radius * 0.38;
    final wing = radius * 0.30;
    final topY = center.dy - halfStem + bob;
    final tipY = center.dy + halfStem + bob;

    // Vertical shaft
    canvas.drawLine(
      Offset(center.dx, topY),
      Offset(center.dx, tipY),
      arrowPaint,
    );
    // Arrow chevron head
    final head = Path()
      ..moveTo(center.dx - wing, tipY - wing)
      ..lineTo(center.dx, tipY)
      ..lineTo(center.dx + wing, tipY - wing);
    canvas.drawPath(head, arrowPaint);
  }

  @override
  bool shouldRepaint(covariant _AnimatedDownloadingIconPainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.isDark != isDark ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.reduceMotion != reduceMotion;
  }
}

/// Reusable 3-dot sheet action for downloading a YouTube Music track (with
/// available quality selection, live progress, cancellation, and removal).
class TrackDownloadActionTile extends ConsumerWidget {
  const TrackDownloadActionTile({
    required this.track,
    this.useCircularBadge = false,
    super.key,
  });

  final MediaTrack track;
  final bool useCircularBadge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final downloadState = ref.watch(musicDownloadProvider);
    final record = downloadState.recordFor(track);
    if (!MusicDownloadController.canDownloadTrack(track) && record == null) {
      return const SizedBox.shrink();
    }

    final task = downloadState.activeTaskFor(track);
    final isInFlight = task?.isInFlight == true;
    final isFailed = task?.status == DownloadTaskStatus.failed;
    final isDownloaded = record != null;

    Widget wrapLeading(Widget child) {
      if (!useCircularBadge) return child;
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: tokens.surfaceHigh,
          shape: BoxShape.circle,
        ),
        child: Center(child: child),
      );
    }

    if (isInFlight && task != null) {
      final reduceMotion = ref.watch(
        appSettingsProvider.select((s) => s.reduceMotion),
      );
      return ListTile(
        key: const Key('track_option_download_progress'),
        contentPadding: EdgeInsets.zero,
        leading: wrapLeading(
          AnimatedDownloadingIcon(
            progress: task.progress,
            color: tokens.accent,
            size: 22,
            strokeWidth: 2.2,
            reduceMotion: reduceMotion,
          ),
        ),
        title: Text(
          'Downloading music',
          style: context.text.titleSmall?.copyWith(color: tokens.ink),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              task.statusLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: task.progress,
                minHeight: 3,
                backgroundColor: tokens.border.withAlpha(110),
                valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
              ),
            ),
          ],
        ),
        trailing: TextButton(
          key: const Key('track_option_download_cancel'),
          onPressed: () {
            HapticFeedback.selectionClick();
            ref.read(musicDownloadProvider.notifier).cancelDownload(task.trackId);
          },
          style: TextButton.styleFrom(
            foregroundColor: tokens.inkMuted,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'Cancel',
            style: context.text.bodySmall?.copyWith(
              color: tokens.inkMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    if (isDownloaded) {
      return ListTile(
        key: const Key('track_option_downloaded'),
        contentPadding: EdgeInsets.zero,
        leading: wrapLeading(
          TyfsIcon(
            TyfsIconGlyph.checkCircle,
            size: 18,
            color: tokens.accent,
          ),
        ),
        title: Text(
          'Downloaded',
          style: context.text.titleSmall?.copyWith(
            color: tokens.accent,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          '${record.compactSubtitle} · tap to change quality',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
        ),
        onTap: MusicDownloadController.canDownloadTrack(track)
            ? () {
                HapticFeedback.selectionClick();
                unawaited(
                  promptDownloadWithQualityPicker(
                    context,
                    ref,
                    track,
                    replaceExisting: true,
                  ),
                );
              }
            : null,
        trailing: TextButton(
          key: const Key('track_option_download_remove'),
          onPressed: () async {
            HapticFeedback.selectionClick();
            final messenger = ScaffoldMessenger.maybeOf(context);
            final removed = await ref
                .read(musicDownloadProvider.notifier)
                .deleteDownload(track);
            if (!context.mounted) return;
            if (removed && messenger != null) {
              showTrackActionFeedback(
                context,
                'Removed "${context.musicTitle(track.title)}" from downloads.',
              );
            }
          },
          style: TextButton.styleFrom(
            foregroundColor: tokens.danger,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'Remove',
            style: context.text.bodySmall?.copyWith(
              color: tokens.danger,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return ListTile(
      key: const Key('track_option_download'),
      contentPadding: EdgeInsets.zero,
      leading: wrapLeading(
        TyfsIcon(
          TyfsIconGlyph.download,
          size: 18,
          color: isFailed ? tokens.danger : tokens.ink,
        ),
      ),
      title: Text(
        isFailed ? 'Retry download' : 'Download music',
        style: context.text.titleSmall?.copyWith(color: tokens.ink),
      ),
      subtitle: Text(
        isFailed
            ? (task?.errorMessage ?? 'Download failed · tap to choose quality')
            : 'Choose quality (FLAC, 320k, Opus/AAC)',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.text.bodySmall?.copyWith(
          color: isFailed ? tokens.danger : tokens.inkMuted,
        ),
      ),
      onTap: () {
        HapticFeedback.selectionClick();
        unawaited(
          promptDownloadWithQualityPicker(
            context,
            ref,
            track,
          ),
        );
      },
    );
  }
}

Future<void> copyTrackLink(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track, {
  VoidCallback? onClose,
}) async {
  HapticFeedback.selectionClick();
  final messenger = ScaffoldMessenger.maybeOf(context);
  final result = await ref.read(musicShareServiceProvider).copyLink(track);
  if (!context.mounted) return;
  if (result.isSuccess) onClose?.call();
  if (messenger != null && messenger.mounted) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(result.feedbackMessage),
      ));
  }
}

Widget? trackCopyLinkButton(
  BuildContext context,
  WidgetRef ref,
  MediaTrack track, {
  bool popSheet = true,
}) {
  if (MusicShareService.buildShareUrl(track).isEmpty) return null;
  return IconButton(
    key: const Key('track_option_copy_link'),
    tooltip: 'Copy link',
    icon: const Icon(Icons.link_rounded),
    onPressed: () => copyTrackLink(
      context,
      ref,
      track,
      onClose: popSheet ? () => Navigator.of(context).pop() : null,
    ),
  );
}

/// Reusable 3-dot sheet action for sharing a track via native OS share sheet
/// or clipboard fallback.
class TrackShareActionTile extends ConsumerWidget {
  const TrackShareActionTile({
    required this.track,
    this.useCircularBadge = false,
    this.popSheetBeforeShare = true,
    super.key,
  });

  final MediaTrack track;
  final bool useCircularBadge;
  final bool popSheetBeforeShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final hasUrl = MusicShareService.buildShareUrl(track).isNotEmpty;

    Widget leadingIcon = TyfsIcon(
      TyfsIconGlyph.share,
      size: 18,
      color: tokens.ink,
    );
    if (useCircularBadge) {
      leadingIcon = Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: tokens.surfaceHigh,
          shape: BoxShape.circle,
        ),
        child: Center(child: leadingIcon),
      );
    }

    return ListTile(
      trailing: trackCopyLinkButton(
        context,
        ref,
        track,
        popSheet: popSheetBeforeShare,
      ),
      key: const Key('track_option_share'),
      contentPadding: EdgeInsets.zero,
      leading: leadingIcon,
      title: Text(
        'Share music',
        style: context.text.titleSmall?.copyWith(color: tokens.ink),
      ),
      subtitle: Text(
        hasUrl ? 'Share YouTube Music link' : 'Share track details',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
      ),
      onTap: () async {
        HapticFeedback.selectionClick();
        final messenger = ScaffoldMessenger.maybeOf(context);
        final shareService = ref.read(musicShareServiceProvider);
        if (popSheetBeforeShare) {
          Navigator.of(context).pop();
        }
        final result = await shareService.shareTrack(track);
        if (result.outcome == ShareMusicOutcome.copiedToClipboard ||
            result.outcome == ShareMusicOutcome.failed) {
          if (context.mounted) {
            showTrackActionFeedback(
              context,
              result.feedbackMessage,
              isError: !result.isSuccess,
            );
          } else if (messenger != null) {
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 3),
                  content: Text(result.feedbackMessage),
                ),
              );
          }
        }
      },
    );
  }
}
