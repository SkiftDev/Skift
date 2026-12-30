import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/audio_fx_state.dart';
import '../../../core/theme/skift_theme.dart';
import '../../deck/widgets/sound_lab_minimal_widgets.dart';

/// Compact, grouped Spatial Audio Services section:
/// "Shapes the stage before the equaliser. Independent of streaming fidelity."
/// Displays the core reference services cleanly inside a unified obsidian
/// container, with an expandable drawer for the additional engines.
class SpatialAudioServicesSection extends StatefulWidget {
  const SpatialAudioServicesSection({
    required this.selectedService,
    required this.onSelected,
    this.capabilities,
    this.onOpenSystemSpatialSettings,
    this.onLiquidGlass = false,
    super.key,
  });

  final SpatialAudioService selectedService;
  final ValueChanged<SpatialAudioService> onSelected;
  final AudioServiceCapabilities? capabilities;
  final VoidCallback? onOpenSystemSpatialSettings;
  final bool onLiquidGlass;

  @override
  State<SpatialAudioServicesSection> createState() =>
      _SpatialAudioServicesSectionState();
}

class _SpatialAudioServicesSectionState
    extends State<SpatialAudioServicesSection> {
  late bool _showMore;

  @override
  void initState() {
    super.initState();
    _showMore = !widget.selectedService.isCoreReference;
  }

  @override
  void didUpdateWidget(covariant SpatialAudioServicesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.selectedService.isCoreReference && !_showMore) {
      _showMore = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGlass = widget.onLiquidGlass;
    final glassShadows = onGlass && isDark
        ? const [
            Shadow(
              color: Color(0x88000000),
              blurRadius: 7,
              offset: Offset(0, 0.8),
            ),
          ]
        : null;
    final fg = onGlass
        ? (isDark ? Colors.white : const Color(0xFF0B0C10))
        : SoundLabMinimalPalette.primaryText(context);
    final muted = onGlass
        ? (isDark ? Colors.white.withAlpha(206) : const Color(0xFF3C3C43))
        : SoundLabMinimalPalette.subtleText(context);
    final hairline = onGlass
        ? (isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(16))
        : SoundLabMinimalPalette.hairline(context);
    final coreServices =
        SpatialAudioService.values.where((s) => s.isCoreReference).toList();
    final extendedServices =
        SpatialAudioService.values.where((s) => !s.isCoreReference).toList();

    final containerBg = onGlass
        ? (isDark ? Colors.white.withAlpha(20) : Colors.white.withAlpha(192))
        : (isDark ? const Color(0xFF0E1014) : context.tokens.surface);
    final containerBorder = onGlass
        ? (isDark ? Colors.white.withAlpha(44) : Colors.white.withAlpha(244))
        : (isDark ? Colors.white.withAlpha(22) : hairline);
    final activeHwLabel = widget.capabilities?.hardwareVendorLabel ?? '';
    final showSystemBadge =
        widget.capabilities != null && widget.capabilities!.spatializerAvailable;

    if (onGlass) {
      return Column(
        key: const Key('spatial_audio_services_section'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Spatial audio',
                    style: context.text.titleSmall?.copyWith(
                      fontSize: 12.2,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                      color: muted,
                      shadows: glassShadows,
                    ),
                  ),
                ),
                if (widget.selectedService.isActive)
                  Text(
                    widget.selectedService.displayName,
                    style: context.text.labelSmall?.copyWith(
                      fontSize: 11.4,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? widget.selectedService.accentColor
                          : Color.lerp(
                                widget.selectedService.accentColor,
                                Colors.black,
                                0.3,
                              ) ??
                              fg,
                      shadows: glassShadows,
                    ),
                  ),
              ],
            ),
          ),
          if (showSystemBadge || activeHwLabel.isNotEmpty) ...[
            _buildCapabilitiesBanner(
              context,
              isDark,
              fg,
              muted,
              hairline,
              onGlass: true,
              shadows: glassShadows,
            ),
            const SizedBox(height: 6),
          ],
          _buildCompactGlassGrid(coreServices, glassShadows),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: containerBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: containerBorder, width: 0.55),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13.4),
              child: Column(
                children: [
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      key: const Key('spatial_more_services_toggle'),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _showMore = !_showMore);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 8.5,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _showMore
                                    ? 'Hide studio engines'
                                    : 'More studio engines (${extendedServices.length})',
                                style: context.text.bodySmall?.copyWith(
                                  color: muted,
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w500,
                                  shadows: glassShadows,
                                ),
                              ),
                            ),
                            Icon(
                              _showMore
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 16.5,
                              color: muted,
                              shadows: glassShadows,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 200),
                    crossFadeState: _showMore
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    firstChild: const SizedBox(width: double.infinity),
                    secondChild: Padding(
                      padding: const EdgeInsets.fromLTRB(7, 0, 7, 7),
                      child: _buildCompactGlassGrid(
                        extendedServices,
                        glassShadows,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      key: const Key('spatial_audio_services_section'),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: containerBorder,
          width: 0.75,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spatial audio',
                      style: context.text.titleSmall?.copyWith(
                        fontSize: 15.2,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Shapes the stage before the equaliser. Independent of streaming fidelity.',
                      style: context.text.bodySmall?.copyWith(
                        fontSize: 11.4,
                        height: 1.28,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.selectedService.isActive) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: widget.selectedService.accentColor
                        .withAlpha(isDark ? 34 : 24),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: widget.selectedService.accentColor
                          .withAlpha(isDark ? 120 : 140),
                      width: 0.7,
                    ),
                  ),
                  child: Text(
                    widget.selectedService.shortLabel,
                    style: SkiftTheme.mono(
                      color: isDark
                          ? widget.selectedService.accentColor
                          : Color.lerp(
                                widget.selectedService.accentColor,
                                Colors.black,
                                0.35,
                              ) ??
                              fg,
                      size: 8.4,
                      weight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (showSystemBadge || activeHwLabel.isNotEmpty) ...[
            const SizedBox(height: 9),
            _buildCapabilitiesBanner(
              context,
              isDark,
              fg,
              muted,
              hairline,
            ),
          ],
          const SizedBox(height: 11),
          for (var i = 0; i < coreServices.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Divider(
                  height: 1,
                  thickness: 0.6,
                  color: isDark ? Colors.white.withAlpha(14) : hairline,
                ),
              ),
            SpatialAudioServiceCard(
              key: Key('spatial_service_card_${coreServices[i].id}'),
              service: coreServices[i],
              selected: widget.selectedService == coreServices[i],
              hardwareDetected:
                  _isHardwareMatched(coreServices[i], widget.capabilities),
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onSelected(coreServices[i]);
              },
            ),
          ],
          const SizedBox(height: 8),
          GestureDetector(
            key: const Key('spatial_more_services_toggle'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _showMore = !_showMore);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Divider(
                      height: 1,
                      thickness: 0.6,
                      color: isDark ? Colors.white.withAlpha(18) : hairline,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _showMore
                              ? 'Hide studio engines'
                              : 'More studio engines (${extendedServices.length})',
                          style: SkiftTheme.mono(
                            color: muted,
                            size: 8.8,
                            weight: FontWeight.w800,
                            letterSpacing: 0.55,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _showMore
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 14,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Divider(
                      height: 1,
                      thickness: 0.6,
                      color: isDark ? Colors.white.withAlpha(18) : hairline,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _showMore
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Column(
              children: [
                const SizedBox(height: 4),
                for (var i = 0; i < extendedServices.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Divider(
                        height: 1,
                        thickness: 0.6,
                        color: isDark ? Colors.white.withAlpha(14) : hairline,
                      ),
                    ),
                  SpatialAudioServiceCard(
                    key: Key('spatial_service_card_${extendedServices[i].id}'),
                    service: extendedServices[i],
                    selected: widget.selectedService == extendedServices[i],
                    hardwareDetected: _isHardwareMatched(
                      extendedServices[i],
                      widget.capabilities,
                    ),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onSelected(extendedServices[i]);
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactGlassGrid(
    List<SpatialAudioService> services,
    List<Shadow>? glassShadows,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 7.0;
        final tileW = (constraints.maxWidth - spacing) * 0.5;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var i = 0; i < services.length; i++)
              SizedBox(
                width: (services.length.isOdd && i == 0)
                    ? constraints.maxWidth
                    : tileW,
                child: SpatialAudioServiceCard(
                  key: Key('spatial_service_card_${services[i].id}'),
                  service: services[i],
                  selected: widget.selectedService == services[i],
                  hardwareDetected:
                      _isHardwareMatched(services[i], widget.capabilities),
                  onLiquidGlass: true,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onSelected(services[i]);
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  bool _isHardwareMatched(
    SpatialAudioService service,
    AudioServiceCapabilities? caps,
  ) {
    if (caps == null) return false;
    return switch (service) {
      SpatialAudioService.dolbyAtmos ||
      SpatialAudioService.dolbyResonance =>
        caps.deviceDolbyAtmosDetected,
      SpatialAudioService.dtsX ||
      SpatialAudioService.imaxEnhanced =>
        caps.deviceDtsDetected,
      SpatialAudioService.diracLive => caps.deviceDiracDetected,
      SpatialAudioService.appleSpatial => caps.spatializerAvailable,
      _ => false,
    };
  }

  Widget _buildCapabilitiesBanner(
    BuildContext context,
    bool isDark,
    Color fg,
    Color muted,
    Color hairline, {
    bool onGlass = false,
    List<Shadow>? shadows,
  }) {
    final caps = widget.capabilities!;
    final badges = <String>[
      if (caps.hardwareVendorLabel.isNotEmpty) caps.hardwareVendorLabel,
      if (caps.spatializerAvailable)
        caps.spatializerEnabled ? 'System Spatial ON' : 'System Spatial Ready',
      if (caps.headTrackerAvailable) 'Head Tracking',
      if (caps.nativeSpatialEngineLoaded) 'Native C++ DSP',
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: onGlass
            ? (isDark ? Colors.white.withAlpha(22) : Colors.white.withAlpha(172))
            : (isDark
                ? Colors.white.withAlpha(8)
                : context.tokens.surfaceHigh.withAlpha(180)),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: onGlass
              ? (isDark ? Colors.white.withAlpha(46) : Colors.white.withAlpha(232))
              : (isDark ? Colors.white.withAlpha(18) : hairline),
          width: 0.65,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.surround_sound_rounded,
            size: 14,
            color: caps.spatializerEnabled
                ? const Color(0xFF4ADE80)
                : muted,
            shadows: shadows,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              badges.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SkiftTheme.mono(
                color: onGlass ? fg : fg.withAlpha(205),
                size: onGlass ? 9.0 : 8.6,
                weight: FontWeight.w700,
              ).copyWith(shadows: shadows),
            ),
          ),
          if (widget.onOpenSystemSpatialSettings != null) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onOpenSystemSpatialSettings?.call();
              },
              child: Text(
                'Settings',
                style: SkiftTheme.mono(
                  color: const Color(0xFF7CC8FF),
                  size: onGlass ? 9.0 : 8.6,
                  weight: FontWeight.w800,
                ).copyWith(shadows: shadows),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Branded row card for a single [SpatialAudioService] displaying its custom
/// vector logo/wordmark, acoustic summary, and optional hardware badge.
class SpatialAudioServiceCard extends StatelessWidget {
  const SpatialAudioServiceCard({
    required this.service,
    required this.selected,
    required this.onTap,
    this.hardwareDetected = false,
    this.onLiquidGlass = false,
    super.key,
  });

  final SpatialAudioService service;
  final bool selected;
  final bool hardwareDetected;
  final bool onLiquidGlass;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassShadows = onLiquidGlass && isDark
        ? const [
            Shadow(
              color: Color(0x88000000),
              blurRadius: 7,
              offset: Offset(0, 0.8),
            ),
          ]
        : null;
    final fg = onLiquidGlass
        ? (isDark ? Colors.white : const Color(0xFF0B0C10))
        : SoundLabMinimalPalette.primaryText(context);
    final muted = onLiquidGlass
        ? (isDark ? Colors.white.withAlpha(206) : const Color(0xFF3C3C43))
        : SoundLabMinimalPalette.subtleText(context);
    final accent = service.accentColor;

    final isOff = service == SpatialAudioService.off;
    final highlightColor = isOff
        ? fg
        : (isDark
            ? accent
            : Color.lerp(accent, Colors.black, 0.25) ?? fg);

    if (onLiquidGlass) {
      final tileBg = selected
          ? (isOff
              ? (isDark
                  ? Colors.white.withAlpha(36)
                  : Colors.black.withAlpha(14))
              : accent.withAlpha(isDark ? 44 : 26))
          : (isDark
              ? Colors.white.withAlpha(20)
              : Colors.white.withAlpha(192));
      final tileBorder = selected
          ? (isOff
              ? Colors.white.withAlpha(isDark ? 120 : 244)
              : accent.withAlpha(isDark ? 175 : 155))
          : (isDark
              ? Colors.white.withAlpha(42)
              : Colors.white.withAlpha(244));

      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8.5),
            decoration: BoxDecoration(
              color: tileBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: tileBorder,
                width: selected ? 0.9 : 0.55,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: isOff
                      ? Row(
                          children: [
                            SpatialServiceBrandMark(
                              service: SpatialAudioService.off,
                              color: selected ? fg : muted,
                              compactIconOnly: true,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Off · Standard stereo',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  fontSize: 12.2,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: fg,
                                  shadows: glassShadows,
                                ),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              height: 16,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: SpatialServiceBrandMark(
                                  service: service,
                                  color: selected
                                      ? (isDark ? Colors.white : highlightColor)
                                      : (isDark
                                          ? Colors.white
                                          : fg.withAlpha(232)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              service.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                fontSize: 10.4,
                                color: selected ? fg : muted,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                shadows: glassShadows,
                              ),
                            ),
                          ],
                        ),
                ),
                if (hardwareDetected && !isOff) ...[
                  const SizedBox(width: 5),
                  Text(
                    'HW',
                    style: SkiftTheme.mono(
                      color: isDark
                          ? const Color(0xFF6EF5A3)
                          : const Color(0xFF15803D),
                      size: 8.2,
                      weight: FontWeight.w800,
                    ).copyWith(shadows: glassShadows),
                  ),
                ],
                if (selected) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.check_rounded,
                    size: 16.5,
                    color: isOff ? fg : highlightColor,
                    shadows: glassShadows,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final bgColor = selected
        ? (isOff
            ? (isDark ? Colors.white.withAlpha(18) : Colors.black.withAlpha(10))
            : accent.withAlpha(isDark ? 30 : 20))
        : Colors.transparent;

    final borderColor = selected
        ? (isOff
            ? fg.withAlpha(isDark ? 95 : 80)
            : accent.withAlpha(isDark ? 150 : 160))
        : Colors.transparent;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: selected ? 11 : 6,
          vertical: 9.5,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: borderColor,
            width: selected ? 0.9 : 0.0,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: isOff
                  ? _buildOffRow(context, fg, muted, glassShadows)
                  : _buildBrandedRow(
                      context,
                      isDark,
                      fg,
                      muted,
                      highlightColor,
                      glassShadows,
                    ),
            ),
            const SizedBox(width: 8),
            if (hardwareDetected && !isOff) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF4ADE80).withAlpha(isDark ? 28 : 22),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF4ADE80).withAlpha(isDark ? 110 : 130),
                    width: 0.6,
                  ),
                ),
                child: Text(
                  'HW',
                  style: SkiftTheme.mono(
                    color: isDark
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF15803D),
                    size: 7.8,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 19,
              height: 19,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? highlightColor : Colors.transparent,
                border: Border.all(
                  color: selected
                      ? highlightColor
                      : (isDark
                          ? Colors.white.withAlpha(64)
                          : Colors.black.withAlpha(56)),
                  width: selected ? 0.0 : 1.35,
                ),
              ),
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      size: 12.5,
                      color: isDark ? const Color(0xFF0A0B0E) : Colors.white,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOffRow(
    BuildContext context,
    Color fg,
    Color muted,
    List<Shadow>? shadows,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withAlpha(selected ? 34 : (onLiquidGlass ? 22 : 12))
                : context.tokens.surfaceHigh,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Center(
            child: SpatialServiceBrandMark(
              service: SpatialAudioService.off,
              color: selected ? fg : muted,
              compactIconOnly: true,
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
                'Off',
                style: context.text.titleSmall?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? fg : fg.withAlpha(onLiquidGlass ? 245 : 220),
                  shadows: shadows,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                service.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  fontSize: 11.1,
                  color: muted,
                  shadows: shadows,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBrandedRow(
    BuildContext context,
    bool isDark,
    Color fg,
    Color muted,
    Color highlightColor,
    List<Shadow>? shadows,
  ) {
    final markColor = selected
        ? (onLiquidGlass && isDark ? Colors.white : highlightColor)
        : (isDark ? Colors.white : fg.withAlpha(232));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 20,
          child: Align(
            alignment: Alignment.centerLeft,
            child: SpatialServiceBrandMark(
              service: service,
              color: markColor,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          service.subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodySmall?.copyWith(
            fontSize: 11.2,
            color: selected ? fg : muted,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            shadows: shadows,
          ),
        ),
        if (service.recommendedFor.isNotEmpty &&
            (!onLiquidGlass || selected)) ...[
          const SizedBox(height: 1.5),
          Text(
            service.recommendedFor,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              fontSize: 10.3,
              color: selected
                  ? (isDark
                      ? highlightColor.withAlpha(235)
                      : highlightColor.withAlpha(215))
                  : muted.withAlpha(185),
              fontWeight: FontWeight.w600,
              shadows: shadows,
            ),
          ),
        ],
      ],
    );
  }
}

/// Luxury horizontal strip of branded Spatial Audio Service logo tiles used in
/// Sound Lab's Spatial module and the Now Playing FX Console.
class CompactAudioServicesStrip extends StatelessWidget {
  const CompactAudioServicesStrip({
    required this.selectedService,
    required this.onSelectService,
    super.key,
  });

  final SpatialAudioService selectedService;
  final ValueChanged<SpatialAudioService> onSelectService;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        addRepaintBoundaries: true,
        itemCount: SpatialAudioService.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final svc = SpatialAudioService.values[index];
          return _CompactSpatialLogoTile(
            key: Key('compact_spatial_service_${svc.id}'),
            service: svc,
            active: selectedService == svc,
            onTap: () {
              HapticFeedback.selectionClick();
              onSelectService(svc);
            },
          );
        },
      ),
    );
  }
}

class _CompactSpatialLogoTile extends StatefulWidget {
  const _CompactSpatialLogoTile({
    required this.service,
    required this.active,
    required this.onTap,
    super.key,
  });

  final SpatialAudioService service;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_CompactSpatialLogoTile> createState() =>
      _CompactSpatialLogoTileState();
}

class _CompactSpatialLogoTileState extends State<_CompactSpatialLogoTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final svc = widget.service;
    final active = widget.active;
    final isOff = svc == SpatialAudioService.off;
    final accent = svc.accentColor;

    final markColor = active
        ? (isOff
            ? (isDark ? const Color(0xFFF8F6F2) : fg)
            : (isDark
                ? Color.lerp(accent, Colors.white, 0.25)!
                : Color.lerp(accent, Colors.black, 0.28) ?? fg))
        : (isDark ? Colors.white.withAlpha(192) : fg.withAlpha(196));

    final borderColor = active
        ? (isOff
            ? fg.withAlpha(isDark ? 120 : 100)
            : accent.withAlpha(isDark ? 175 : 165))
        : (isDark
            ? Colors.white.withAlpha(28)
            : SoundLabMinimalPalette.hairline(context));

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: isOff ? 13 : 14,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: active
                  ? (isOff
                      ? (isDark
                          ? [
                              Colors.white.withAlpha(38),
                              Colors.white.withAlpha(16),
                            ]
                          : [
                              Colors.black.withAlpha(18),
                              Colors.black.withAlpha(8),
                            ])
                      : [
                          accent.withAlpha(isDark ? 68 : 42),
                          accent.withAlpha(isDark ? 24 : 16),
                        ])
                  : (isDark
                      ? [
                          Colors.white.withAlpha(18),
                          Colors.white.withAlpha(8),
                        ]
                      : [
                          Colors.white.withAlpha(190),
                          Colors.white.withAlpha(140),
                        ]),
            ),
            border: Border.all(
              color: borderColor,
              width: active ? 1.0 : 0.75,
            ),
          ),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isOff) ...[
                  SpatialServiceBrandMark(
                    service: svc,
                    color: markColor,
                    compactIconOnly: true,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Off',
                    style: context.text.labelMedium?.copyWith(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? markColor : muted,
                    ),
                  ),
                ] else
                  SpatialServiceBrandMark(
                    service: svc,
                    color: markColor,
                  ),
                if (active) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 15,
                    height: 15,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isOff
                          ? (isDark ? Colors.white : fg)
                          : accent,
                    ),
                    child: Center(
                      child: Icon(
                        Icons.check_rounded,
                        size: 10,
                        color: isDark ? const Color(0xFF101014) : Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Crisp vector brand wordmarks & emblems for every Spatial Audio Service.
class SpatialServiceBrandMark extends StatelessWidget {
  const SpatialServiceBrandMark({
    required this.service,
    required this.color,
    this.compactIconOnly = false,
    super.key,
  });

  final SpatialAudioService service;
  final Color color;
  final bool compactIconOnly;

  static const String _offStereoSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="9.2" cy="8.5" r="3.1" fill="currentColor"/>
  <path d="M4.2 18.2C4.2 15.1 6.4 13.1 9.2 13.1C12.0 13.1 14.2 15.1 14.2 18.2" fill="currentColor"/>
  <path d="M15.8 7.5C17.0 8.7 17.6 10.2 17.6 11.8C17.6 13.4 17.0 14.9 15.8 16.1" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
  <path d="M18.3 5.2C20.1 7.0 21.1 9.3 21.1 11.8C21.1 14.3 20.1 16.6 18.3 18.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
</svg>''';

  static const String _dolbyDoubleDSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 28 18" fill="none">
  <path d="M2 2H6.6C10.1 2 12.8 5.0 12.8 9C12.8 13.0 10.1 16 6.6 16H2V2Z" fill="currentColor"/>
  <path d="M26 2H21.4C17.9 2 15.2 5.0 15.2 9C15.2 13.0 17.9 16 21.4 16H26V2Z" fill="currentColor"/>
</svg>''';

  static const String _dolbyResonanceSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 18" fill="none">
  <path d="M4.2 4.6C2.4 6.0 1.6 7.4 1.6 9C1.6 10.6 2.4 12.0 4.2 13.4" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>
  <path d="M6.8 6.2C5.7 7.1 5.1 8.0 5.1 9C5.1 10.0 5.7 10.9 6.8 11.8" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>
  <path d="M9.6 2.5H13.6C16.8 2.5 19.1 5.3 19.1 9C19.1 12.7 16.8 15.5 13.6 15.5H9.6V2.5Z" fill="currentColor"/>
  <path d="M30.4 2.5H26.4C23.2 2.5 20.9 5.3 20.9 9C20.9 12.7 23.2 15.5 26.4 15.5H30.4V2.5Z" fill="currentColor"/>
  <path d="M33.2 6.2C34.3 7.1 34.9 8.0 34.9 9C34.9 10.0 34.3 10.9 33.2 11.8" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>
  <path d="M35.8 4.6C37.6 6.0 38.4 7.4 38.4 9C38.4 10.6 37.6 12.0 35.8 13.4" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>
</svg>''';

  static const String _meridianMarkSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20" fill="none">
  <rect x="1.5" y="1.5" width="17" height="17" rx="2.2" stroke="currentColor" stroke-width="1.5"/>
  <path d="M4.5 14.5L6.5 6.8C6.9 5.8 8.3 5.8 8.6 6.9L9.8 12.2L11.4 7.0C11.8 5.8 13.2 5.9 13.5 7.0L15.4 14.5" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''';

  static const String _sony360Svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 22 22" fill="none">
  <circle cx="11" cy="11" r="8.6" stroke="currentColor" stroke-width="1.5"/>
  <ellipse cx="11" cy="11" rx="8.6" ry="3.8" stroke="currentColor" stroke-width="1.3"/>
  <ellipse cx="11" cy="11" rx="3.8" ry="8.6" stroke="currentColor" stroke-width="1.3"/>
  <circle cx="11" cy="11" r="2.1" fill="currentColor"/>
</svg>''';

  static const String _hrtfSpatialSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 22 22" fill="none">
  <circle cx="11" cy="10" r="3.4" fill="currentColor"/>
  <path d="M6.2 17.5C6.2 14.9 8.3 13.2 11 13.2C13.7 13.2 15.8 14.9 15.8 17.5" fill="currentColor"/>
  <path d="M3.2 10.5C3.2 6.0 6.7 2.8 11 2.8C15.3 2.8 18.8 6.0 18.8 10.5" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>
  <path d="M5.6 10.4C5.6 7.4 8.0 5.3 11 5.3C14.0 5.3 16.4 7.4 16.4 10.4" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"/>
</svg>''';

  static const String _auro3dSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 22 22" fill="none">
  <path d="M3 16.5L11 12.8L19 16.5" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M4.8 11.4L11 8.4L17.2 11.4" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M7.2 6.4L11 4.2L14.8 6.4" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''';

  static const String _wavesNxSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 22 22" fill="none">
  <path d="M2.5 14.5C5.2 14.5 6.2 6.5 9.0 6.5C11.8 6.5 12.2 16.0 15.0 16.0C17.2 16.0 18.0 10.5 19.5 10.5" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>
  <circle cx="11" cy="11" r="9.2" stroke="currentColor" stroke-width="1.2" stroke-opacity="0.45"/>
</svg>''';

  static const String _bbeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 22 22" fill="none">
  <path d="M3 14.5L7.5 6.5L11 12.5L14.5 5.5L19 14.5" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
  <line x1="3" y1="17.5" x2="19" y2="17.5" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>
</svg>''';

  Widget _svg(String data, double w, double h) {
    return SvgPicture.string(
      data,
      width: w,
      height: h,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (service == SpatialAudioService.off) {
      return _svg(_offStereoSvg, 16, 16);
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: switch (service) {
      SpatialAudioService.off => _svg(_offStereoSvg, 16, 16),
      SpatialAudioService.dolbyAtmos => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _svg(_dolbyDoubleDSvg, 18, 12),
            const SizedBox(width: 6),
            Text(
              'Dolby Atmos',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.4,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: color,
              ),
            ),
          ],
        ),
      SpatialAudioService.dolbyResonance => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _svg(_dolbyResonanceSvg, 25, 12),
            const SizedBox(width: 6),
            Text(
              'Dolby Resonance',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.4,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: color,
              ),
            ),
          ],
        ),
      SpatialAudioService.diracLive => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'DIRAC',
              style: context.text.titleSmall?.copyWith(
                fontSize: 14.0,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
                color: color,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              'LIVE',
              style: context.text.labelSmall?.copyWith(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
                color: color.withAlpha(195),
              ),
            ),
          ],
        ),
      SpatialAudioService.dtsX => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'dts',
              style: context.text.titleMedium?.copyWith(
                fontSize: 16.2,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.7,
                height: 1.0,
                color: color,
              ),
            ),
            Text(
              ':X',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.2,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                height: 1.0,
                color: color,
              ),
            ),
          ],
        ),
      SpatialAudioService.meridian => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _svg(_meridianMarkSvg, 14, 14),
            const SizedBox(width: 6),
            Text(
              'MERIDIAN',
              style: context.text.titleSmall?.copyWith(
                fontSize: 12.6,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.4,
                color: color,
              ),
            ),
          ],
        ),
      SpatialAudioService.thx => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 36, height: 1.4, color: color),
            const SizedBox(height: 0.5),
            Text(
              'THX',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.6,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
                height: 1.05,
                color: color,
              ),
            ),
            const SizedBox(height: 0.5),
            Container(width: 36, height: 1.0, color: color.withAlpha(185)),
          ],
        ),
      SpatialAudioService.sony360Ra => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _svg(_sony360Svg, 14.5, 14.5),
            const SizedBox(width: 6),
            Text(
              '360 Reality Audio',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.0,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.15,
                color: color,
              ),
            ),
          ],
        ),
      SpatialAudioService.appleSpatial => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _svg(_hrtfSpatialSvg, 14.5, 14.5),
            const SizedBox(width: 6),
            Text(
              'Spatial Audio HRTF',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.0,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.15,
                color: color,
              ),
            ),
          ],
        ),
      SpatialAudioService.auro3d => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _svg(_auro3dSvg, 14.5, 14.5),
            const SizedBox(width: 6),
            Text(
              'Auro-3D',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.2,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.15,
                color: color,
              ),
            ),
          ],
        ),
      SpatialAudioService.imaxEnhanced => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'IMAX',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.6,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.0,
                color: color,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              'ENHANCED',
              style: context.text.labelSmall?.copyWith(
                fontSize: 9.0,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: color.withAlpha(200),
              ),
            ),
          ],
        ),
      SpatialAudioService.wavesNx => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _svg(_wavesNxSvg, 14.5, 14.5),
            const SizedBox(width: 6),
            Text(
              'WAVES Nx',
              style: context.text.titleSmall?.copyWith(
                fontSize: 13.0,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: color,
              ),
            ),
          ],
        ),
      SpatialAudioService.bbeSonic => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _svg(_bbeSvg, 14.5, 14.5),
            const SizedBox(width: 6),
            Text(
              'BBE Sonic Maximizer',
              style: context.text.titleSmall?.copyWith(
                fontSize: 12.8,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.1,
                color: color,
              ),
            ),
          ],
        ),
      },
    );
  }
}
