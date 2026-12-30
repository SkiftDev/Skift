import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/flac_authenticity/flac_authenticity.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/classic_settings_icons.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';

/// Returns the accent tint representing a [FlacAuthenticityStatus].
Color flacStatusAccent(FlacAuthenticityStatus status, SkiftThemeTokens tokens) {
  return switch (status) {
    FlacAuthenticityStatus.authentic => const Color(0xFF4ADE80),
    FlacAuthenticityStatus.lossyTranscode => tokens.danger,
    FlacAuthenticityStatus.upsampledHires => const Color(0xFFF5B85B),
    FlacAuthenticityStatus.fakeBitDepth => const Color(0xFFF5B85B),
    FlacAuthenticityStatus.corrupted => tokens.danger,
    FlacAuthenticityStatus.inconclusive => tokens.inkMuted,
  };
}

/// Clean borderless icon + label summarizing a FLAC track's authenticity status.
class FlacAuthenticityBadge extends StatelessWidget {
  const FlacAuthenticityBadge({
    required this.result,
    this.prominent = false,
    super.key,
  });

  final FlacAuthenticityResult result;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tint = flacStatusAccent(result.status, tokens);
    final useClassicSvg = !tokens.isMinxM3e;
    final (
      String label,
      String summary,
      IconData materialIcon,
      String classicSvg,
    ) = switch (result.status) {
      FlacAuthenticityStatus.authentic => (
          'Verified Lossless',
          'Full-bandwidth authentic lossless audio',
          Icons.verified_rounded,
          ClassicSettingsIcons.verifiedSeal,
        ),
      FlacAuthenticityStatus.lossyTranscode => (
          'Suspected Transcode',
          'High-frequency shelf indicates lossy source',
          Icons.warning_amber_rounded,
          ClassicSettingsIcons.removeCircle,
        ),
      FlacAuthenticityStatus.upsampledHires => (
          'Upsampled Hi-Res',
          'Content matches standard CD bandwidth',
          Icons.trending_up_rounded,
          ClassicSettingsIcons.waveform,
        ),
      FlacAuthenticityStatus.fakeBitDepth => (
          'Fake 24-Bit',
          'Effective resolution is lower than container',
          Icons.error_outline_rounded,
          ClassicSettingsIcons.infoCircle,
        ),
      FlacAuthenticityStatus.corrupted => (
          'Corrupted FLAC',
          'Frame CRC or MD5 checksum mismatch detected',
          Icons.cancel_outlined,
          ClassicSettingsIcons.removeCircle,
        ),
      FlacAuthenticityStatus.inconclusive => (
          'Inconclusive',
          'Insufficient high-frequency content to classify',
          Icons.help_outline_rounded,
          ClassicSettingsIcons.infoCircle,
        ),
    };

    if (prominent) {
      final muted = SkiftGlassFeatureModal.mutedInk(context);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (useClassicSvg)
            ClassicSettingsIcons.build(
              classicSvg,
              context: context,
              size: 22,
              color: tint,
            )
          else
            Icon(materialIcon, size: 22, color: tint),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    fontFamily: 'Urbanist',
                    color: tint,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 1.5),
                Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: muted,
                    fontSize: 11.4,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (useClassicSvg)
          ClassicSettingsIcons.build(
            classicSvg,
            context: context,
            size: 13.5,
            color: tint,
          )
        else
          Icon(materialIcon, size: 13.5, color: tint),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SkiftTheme.mono(
              color: tint,
              size: 9.6,
              weight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// Detailed FLAC Authenticity & Integrity card embedded in [LocalFileDetailsSheet].
class FlacAuthenticityInspectorCard extends ConsumerWidget {
  const FlacAuthenticityInspectorCard({
    required this.filePath,
    super.key,
  });

  final String filePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    final authState = ref.watch(flacAuthenticityProvider);
    final result = authState.resultFor(filePath);
    final analyzing = authState.isAnalyzing(filePath);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Text(
            'FLAC AUTHENTICITY & INTEGRITY',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SkiftTheme.mono(
              color: muted,
              size: 9.5,
              weight: FontWeight.w700,
              letterSpacing: 0.85,
            ),
          ),
        ),
        Container(
          key: const Key('flac_authenticity_inspector_card'),
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: result != null
                  ? flacStatusAccent(result.status, tokens).withAlpha(110)
                  : line,
              width: 0.7,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (analyzing) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    color: tokens.accent,
                    backgroundColor: line,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Decoding FLAC segments & running spectral analysis…',
                  style: context.text.bodySmall?.copyWith(color: muted),
                ),
              ] else if (result == null) ...[
                Text(
                  'Inspect STREAMINFO, CRC-8/16 integrity, effective bit depth & spectral cutoff.',
                  style: context.text.bodySmall?.copyWith(
                    color: muted,
                    fontSize: 11.8,
                    height: 1.32,
                  ),
                ),
              ] else ...[
                // Primary Verdict Hero at top of card
                FlacAuthenticityBadge(result: result, prominent: true),
                Padding(
                  padding: const EdgeInsets.only(top: 11, bottom: 3),
                  child: Divider(height: 0.65, thickness: 0.65, color: line),
                ),
                // Supporting technical metrics
                _MetricRow(
              label: 'ESTIMATED CUTOFF',
              value: result.formattedCutoff,
              accent: flacStatusAccent(result.status, tokens),
            ),
            _MetricRow(
              label: 'CONFIDENCE',
              value: '${(result.confidence * 100).round()}%',
            ),
            _MetricRow(
              label: 'BIT DEPTH (EFFECTIVE)',
              value: result.effectiveBitDepth != null
                  ? '${result.effectiveBitDepth}-bit in ${result.containerBitDepth}-bit container'
                  : '${result.containerBitDepth}-bit container',
              accent: result.status == FlacAuthenticityStatus.fakeBitDepth
                  ? const Color(0xFFF5B85B)
                  : null,
            ),
            _MetricRow(
              label: 'INTEGRITY / MD5',
              value: result.md5Status.label,
              accent: result.md5Status == FlacMd5Status.verified
                  ? const Color(0xFF4ADE80)
                  : (result.md5Status == FlacMd5Status.mismatch
                      ? tokens.danger
                      : null),
              isLast: true,
            ),
            if (result.bandEnergiesDb.isNotEmpty) ...[
              const SizedBox(height: 8),
              _MiniSpectrumStrip(
                energiesDb: result.bandEnergiesDb,
                frequenciesHz: result.bandFrequenciesHz,
                accent: flacStatusAccent(result.status, tokens),
              ),
            ],
            if (result.errorDetail != null && result.errorDetail!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                result.errorDetail!,
                style: context.text.bodySmall?.copyWith(
                  color: tokens.danger,
                  fontSize: 11,
                ),
              ),
            ],
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _CompactActionBtn(
                  key: const Key('flac_verify_fast_btn'),
                  label: result == null ? 'Analyze Track' : 'Re-check (Fast)',
                  icon: Icons.graphic_eq_rounded,
                  primary: true,
                  disabled: analyzing || kIsWeb,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(flacAuthenticityProvider.notifier).analyzeFile(
                          filePath,
                          mode: FlacIntegrityMode.fast,
                          forceRefresh: result != null,
                        );
                  },
                ),
              ),
              const SizedBox(width: 8),
                  Expanded(
                    child: _CompactActionBtn(
                      key: const Key('flac_verify_full_md5_btn'),
                      label: 'Full MD5 Check',
                      icon: Icons.verified_outlined,
                      primary: false,
                      disabled: analyzing || kIsWeb,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(flacAuthenticityProvider.notifier).analyzeFile(
                              filePath,
                              mode: FlacIntegrityMode.full,
                              forceRefresh: true,
                            );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    this.accent,
    this.isLast = false,
  });

  final String label;
  final String value;
  final Color? accent;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final fg = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                label,
                style: SkiftTheme.mono(
                  color: muted,
                  size: 9.2,
                  weight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: accent ?? fg,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!isLast) Divider(height: 0.6, thickness: 0.6, color: line),
      ],
    );
  }
}

class _MiniSpectrumStrip extends StatelessWidget {
  const _MiniSpectrumStrip({
    required this.energiesDb,
    required this.frequenciesHz,
    required this.accent,
  });

  final List<double> energiesDb;
  final List<double> frequenciesHz;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    final maxKhz = frequenciesHz.isNotEmpty
        ? (frequenciesHz.last / 1000.0).round()
        : 22;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      decoration: BoxDecoration(
        color: softFill,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: line, width: 0.7),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 44,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < energiesDb.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: FractionallySizedBox(
                        heightFactor:
                            ((energiesDb[i] + 115.0) / 105.0).clamp(0.06, 1.0),
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          decoration: BoxDecoration(
                            color: accent.withAlpha(
                              i >= energiesDb.length * 0.7 ? 230 : 155,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '1 kHz',
                style: SkiftTheme.mono(color: muted, size: 8.5),
              ),
              Text(
                '16 kHz',
                style: SkiftTheme.mono(color: muted, size: 8.5),
              ),
              Text(
                '$maxKhz kHz',
                style: SkiftTheme.mono(color: muted, size: 8.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactActionBtn extends StatelessWidget {
  const _CompactActionBtn({
    required this.label,
    required this.icon,
    required this.primary,
    required this.disabled,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool primary;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final softFill = SkiftGlassFeatureModal.cardFill(context);
    final line = SkiftGlassFeatureModal.hairline(context);
    final primaryInk = SkiftGlassFeatureModal.primaryInk(context);
    final bg = primary ? tokens.accent : softFill;
    final fg = primary ? tokens.onAccent : primaryInk;

    return Material(
      color: disabled ? bg.withAlpha(130) : bg,
      borderRadius: BorderRadius.circular(11),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled ? null : onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: primary ? null : Border.all(color: line, width: 0.75),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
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
