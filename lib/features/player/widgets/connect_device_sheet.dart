import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/audio_output_service.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import 'audio_output_svg_icons.dart';

/// Redesigned Spotify Connect-concept "Connect to a device" bottom sheet.
///
/// Features:
/// - Atmospheric radial theme-accent glow over frosted glass
/// - Smart hardware-silhouette duotone SVG icons (earbuds, over-ear headphones,
///   portable speakers, car audio, USB-C DAC, wired headphones, HDMI, phone)
/// - Animated acoustic halo rings & live 4-bar equalizer on the active stage
/// - Clean technical metadata chips (protocol + sample rate)
/// - Tactile glass device switcher rows with one-tap ExoPlayer routing
/// - Signature pill-track hardware volume fader with mute toggle
/// - Two-column Bluetooth pairing & Android System Output Switcher cards
class ConnectDeviceSheet extends ConsumerStatefulWidget {
  const ConnectDeviceSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss Audio Output',
      barrierColor: Colors.black.withAlpha(22),
      transitionDuration: MinxM3ePlayerMotion.glassDuration,
      pageBuilder: (dialogContext, anim, secondaryAnim) {
        return const SafeArea(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              child: Material(
                type: MaterialType.transparency,
                child: ConnectDeviceSheet(),
              ),
            ),
          ),
        );
      },
      transitionBuilder: MinxM3ePlayerMotion.glassDialogTransition,
    );
  }

  @override
  ConsumerState<ConnectDeviceSheet> createState() => _ConnectDeviceSheetState();
}

class _ConnectDeviceSheetState extends ConsumerState<ConnectDeviceSheet> {
  double? _draggingVolume;
  double _volumeBeforeMute = 0.6;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(audioOutputProvider.notifier).refresh());
    });
  }

  List<String> _metadataChipsFor(AudioOutputDevice device) {
    final chips = <String>[];
    final parts = device.subtitle
        .split('·')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isNotEmpty) {
      chips.addAll(parts.take(2));
    } else {
      switch (device.kind) {
        case AudioOutputDeviceKind.bluetooth:
          chips.add('Bluetooth');
          break;
        case AudioOutputDeviceKind.usb:
          chips.add('USB-C DAC');
          break;
        case AudioOutputDeviceKind.wired:
          chips.add('Wired Audio');
          break;
        case AudioOutputDeviceKind.hdmi:
          chips.add('HDMI Output');
          break;
        case AudioOutputDeviceKind.speaker:
          chips.add('Built-in Speaker');
          break;
        case AudioOutputDeviceKind.other:
          chips.add('Audio Output');
          break;
      }
    }
    if (device.maxSampleRateHz >= 44100 &&
        !chips.any((c) => c.toLowerCase().contains('khz'))) {
      final rate = device.maxSampleRateHz % 1000 == 0
          ? '${device.maxSampleRateHz ~/ 1000} kHz'
          : '${(device.maxSampleRateHz / 1000.0).toStringAsFixed(1)} kHz';
      chips.add(rate);
    }
    return chips;
  }

  AudioOutputActionGlyph _volumeGlyphFor(double v) {
    if (v <= 0.01) return AudioOutputActionGlyph.volumeMute;
    if (v < 0.5) return AudioOutputActionGlyph.volumeLow;
    return AudioOutputActionGlyph.volumeHigh;
  }

  void _toggleMute(double currentVolume) {
    HapticFeedback.selectionClick();
    if (currentVolume > 0.02) {
      _volumeBeforeMute = currentVolume;
      unawaited(ref.read(audioOutputProvider.notifier).setVolume(0.0));
    } else {
      final restored = _volumeBeforeMute.clamp(0.15, 1.0);
      unawaited(ref.read(audioOutputProvider.notifier).setVolume(restored));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final outputState = ref.watch(audioOutputProvider);
    final isPlaying = ref.watch(
      audioControllerProvider.select((s) => s.isPlaying),
    );
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final activeDevice = outputState.activeDevice;
    final activeForm = AudioOutputVisualForm.detect(activeDevice);
    final otherDevices = outputState.devices
        .where((d) => d.id != activeDevice.id)
        .toList(growable: false);
    final effectiveVolume = (_draggingVolume ?? outputState.volume).clamp(
      0.0,
      1.0,
    );
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    final softCardFill =
        isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9);
    final liveGreen =
        isDark ? const Color(0xFF7BE4A8) : const Color(0xFF15803D);
    final activeChips = _metadataChipsFor(activeDevice);
    final routeChipLabel =
        activeChips.isNotEmpty ? activeChips.join(' · ') : 'Audio Output';

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(400.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      320.0,
      math.min(math.min(usableH * 0.84, 650.0), usableH - 40.0),
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          key: const Key('connect_device_sheet'),
          width: modalWidth,
          decoration: BoxDecoration(
            borderRadius: modalRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 26),
                blurRadius: 34,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: modalRadius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: modalRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF222832).withAlpha(132),
                            const Color(0xFF151922).withAlpha(150),
                          ]
                        : [
                            Colors.white.withAlpha(176),
                            const Color(0xFFF5F6FA).withAlpha(192),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(42)
                        : Colors.black.withAlpha(18),
                    width: 0.75,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Clean optically centered header
                            SizedBox(
                              width: double.infinity,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Connect to a device',
                                    textAlign: TextAlign.center,
                                    style: context.text.titleLarge?.copyWith(
                                      color: fg,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 18.5,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Audio output & volume',
                                    textAlign: TextAlign.center,
                                    style: context.text.bodySmall?.copyWith(
                                      color: muted,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Unified Hero Card: Active Device + Live Volume Slider
                            Container(
                              key: const Key('connect_active_device_card'),
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(
                                14,
                                14,
                                14,
                                12,
                              ),
                              decoration: BoxDecoration(
                                color: softCardFill,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      _ActiveDeviceEmblemStage(
                                        form: activeForm,
                                        accent: fg,
                                        liveColor: liveGreen,
                                        isPlaying: isPlaying && !reduceMotion,
                                        isDark: isDark,
                                      ),
                                      const SizedBox(width: 13),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: AnimatedSwitcher(
                                                    duration: reduceMotion
                                                        ? Duration.zero
                                                        : const Duration(
                                                            milliseconds: 220,
                                                          ),
                                                    layoutBuilder: (
                                                      currentChild,
                                                      previous,
                                                    ) =>
                                                        Align(
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      child: currentChild ??
                                                          const SizedBox
                                                              .shrink(),
                                                    ),
                                                    child: Text(
                                                      activeDevice.name,
                                                      key: const Key(
                                                        'connect_active_device_name',
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: context
                                                          .text.titleMedium
                                                          ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 16.5,
                                                        height: 1.18,
                                                        letterSpacing: -0.2,
                                                        color: fg,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                _LiveBarsIndicator(
                                                  color: liveGreen,
                                                  animate: isPlaying &&
                                                      !reduceMotion,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: liveGreen.withAlpha(
                                                  isDark ? 24 : 18,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: liveGreen.withAlpha(
                                                    isDark ? 96 : 86,
                                                  ),
                                                  width: 0.7,
                                                ),
                                              ),
                                              child: Text(
                                                routeChipLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: context.text.bodySmall
                                                    ?.copyWith(
                                                  color: liveGreen,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  height: 1.1,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 12,
                                      bottom: 8,
                                    ),
                                    child: Divider(
                                      height: 0.65,
                                      thickness: 0.65,
                                      color: hairline,
                                    ),
                                  ),
                                  // Integrated Volume Control inside Hero Card
                                  Row(
                                    children: [
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () =>
                                            _toggleMute(effectiveVolume),
                                        child: SizedBox(
                                          width: 28,
                                          height: 28,
                                          child: Center(
                                            child: AudioOutputActionSvg(
                                              glyph: _volumeGlyphFor(
                                                effectiveVolume,
                                              ),
                                              size: 16.5,
                                              color: effectiveVolume <= 0.01
                                                  ? muted
                                                  : fg,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: SizedBox(
                                          height: 28,
                                          child: SliderTheme(
                                            data: SliderTheme.of(context)
                                                .copyWith(
                                              trackHeight: 5.0,
                                              activeTrackColor: liveGreen,
                                              inactiveTrackColor: isDark
                                                  ? Colors.white.withAlpha(24)
                                                  : Colors.black.withAlpha(18),
                                              thumbColor:
                                                  isDark ? Colors.white : fg,
                                              overlayColor:
                                                  liveGreen.withAlpha(26),
                                              overlayShape:
                                                  const RoundSliderOverlayShape(
                                                overlayRadius: 13,
                                              ),
                                              trackShape:
                                                  const RoundedRectSliderTrackShape(),
                                              thumbShape:
                                                  const RoundSliderThumbShape(
                                                enabledThumbRadius: 6.5,
                                                elevation: 1.5,
                                              ),
                                            ),
                                            child: Slider(
                                              key: const Key(
                                                'connect_device_volume_slider',
                                              ),
                                              value: effectiveVolume,
                                              divisions: outputState
                                                      .preciseVolumeEnabled
                                                  ? 100
                                                  : null,
                                              onChanged: (v) {
                                                setState(
                                                  () => _draggingVolume = v,
                                                );
                                                unawaited(
                                                  ref
                                                      .read(
                                                        audioOutputProvider
                                                            .notifier,
                                                      )
                                                      .setVolume(v),
                                                );
                                              },
                                              onChangeEnd: (_) {
                                                setState(
                                                  () => _draggingVolume = null,
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (outputState.preciseVolumeEnabled) ...[
                                        const SizedBox(width: 4),
                                        _MicroStepButton(
                                          key: const Key(
                                            'connect_precise_vol_minus_btn',
                                          ),
                                          label: '−',
                                          isDark: isDark,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            unawaited(
                                              ref
                                                  .read(
                                                    audioOutputProvider
                                                        .notifier,
                                                  )
                                                  .stepPreciseVolume(-1),
                                            );
                                          },
                                        ),
                                        const SizedBox(width: 4),
                                        _MicroStepButton(
                                          key: const Key(
                                            'connect_precise_vol_plus_btn',
                                          ),
                                          label: '+',
                                          isDark: isDark,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            unawaited(
                                              ref
                                                  .read(
                                                    audioOutputProvider
                                                        .notifier,
                                                  )
                                                  .stepPreciseVolume(1),
                                            );
                                          },
                                        ),
                                      ],
                                      const SizedBox(width: 6),
                                      SizedBox(
                                        width: 34,
                                        child: Text(
                                          '${(_draggingVolume != null ? (_draggingVolume! * 100).round() : outputState.displayVolumePercent)}%',
                                          key: const Key(
                                            'connect_volume_percent_text',
                                          ),
                                          textAlign: TextAlign.right,
                                          style: SkiftTheme.mono(
                                            color: fg,
                                            size: 11,
                                            weight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 16),

                            // Section 1: Switch Output + inline Scan action
                            Row(
                              children: [
                                Text(
                                  'SWITCH OUTPUT',
                                  style: SkiftTheme.mono(
                                    color: muted,
                                    size: 10.0,
                                    weight: FontWeight.w600,
                                    letterSpacing: 1.05,
                                  ),
                                ),
                                const Spacer(),
                                Semantics(
                                  button: true,
                                  label: 'Scan for devices',
                                  child: GestureDetector(
                                    key: const Key(
                                      'connect_device_refresh_btn',
                                    ),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      unawaited(
                                        ref
                                            .read(audioOutputProvider.notifier)
                                            .refresh(userInitiated: true),
                                      );
                                      ref
                                          .read(audioEngineProvider.notifier)
                                          .refreshTelemetry();
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2,
                                        horizontal: 4,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          outputState.isRefreshing
                                              ? SizedBox(
                                                  width: 12,
                                                  height: 12,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 1.7,
                                                    color: muted,
                                                  ),
                                                )
                                              : AudioOutputActionSvg(
                                                  glyph: AudioOutputActionGlyph
                                                      .refresh,
                                                  size: 13.5,
                                                  color: muted,
                                                ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Scan',
                                            style: context.text.bodySmall
                                                ?.copyWith(
                                              color: muted,
                                              fontSize: 11.8,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (otherDevices.isEmpty)
                              Padding(
                                key: const Key('connect_no_other_devices_hint'),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: [
                                    _StageCircleNode(
                                      borderColor: hairline,
                                      fillColor: softCardFill,
                                      child: AudioOutputActionSvg(
                                        glyph: AudioOutputActionGlyph.radarScan,
                                        size: 14.5,
                                        color: muted,
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Text(
                                        'No other audio outputs nearby',
                                        style: context.text.bodySmall?.copyWith(
                                          color: muted,
                                          fontSize: 12.8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0;
                                      i < otherDevices.length;
                                      i++) ...[
                                    _SelectableDeviceTile(
                                      key: Key(
                                        'connect_device_row_${otherDevices[i].id}',
                                      ),
                                      device: otherDevices[i],
                                      fg: fg,
                                      muted: muted,
                                      hairline: hairline,
                                      nodeFill: softCardFill,
                                      onTap: () async {
                                        HapticFeedback.selectionClick();
                                        await ref
                                            .read(audioOutputProvider.notifier)
                                            .selectDevice(otherDevices[i]);
                                      },
                                    ),
                                    if (i < otherDevices.length - 1)
                                      Divider(
                                        height: 0.6,
                                        thickness: 0.6,
                                        indent: 42,
                                        color: hairline,
                                      ),
                                  ],
                                ],
                              ),

                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Divider(
                                height: 0.65,
                                thickness: 0.65,
                                color: hairline,
                              ),
                            ),

                            // Section 2: Precise Volume + Clean Quick Action Pills
                            GestureDetector(
                              key: const Key('connect_precise_volume_row'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                unawaited(
                                  ref
                                      .read(audioOutputProvider.notifier)
                                      .setPreciseVolumeEnabled(
                                        !outputState.preciseVolumeEnabled,
                                      ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Row(
                                  children: [
                                    _StageCircleNode(
                                      borderColor: hairline,
                                      fillColor: softCardFill,
                                      child: AudioOutputActionSvg(
                                        glyph: AudioOutputActionGlyph
                                            .preciseVolume,
                                        size: 14.5,
                                        color: outputState.preciseVolumeEnabled
                                            ? liveGreen
                                            : muted,
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              'Precise volume',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: context.text.bodyMedium
                                                  ?.copyWith(
                                                color: fg,
                                                fontWeight: FontWeight.w500,
                                                fontSize: 13.8,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '±1%',
                                            style: SkiftTheme.mono(
                                              color: outputState
                                                      .preciseVolumeEnabled
                                                  ? liveGreen
                                                  : muted,
                                              size: 10.0,
                                              weight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SkiftLuxurySwitch(
                                      key: const Key(
                                        'connect_precise_volume_switch',
                                      ),
                                      value: outputState.preciseVolumeEnabled,
                                      activeColor: isDark
                                          ? const Color(0xFF34D058)
                                          : const Color(0xFF15803D),
                                      compact: true,
                                      semanticsLabel: 'Precise volume',
                                      onChanged: (next) {
                                        HapticFeedback.selectionClick();
                                        unawaited(
                                          ref
                                              .read(
                                                audioOutputProvider.notifier,
                                              )
                                              .setPreciseVolumeEnabled(next),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 12),

                            Row(
                              children: [
                                Expanded(
                                  child: _ConnectConceptActionCard(
                                    key: const Key(
                                      'connect_pair_bluetooth_btn',
                                    ),
                                    glyph: AudioOutputActionGlyph.pairBluetooth,
                                    title: 'Pair Bluetooth',
                                    fg: fg,
                                    muted: muted,
                                    fill: softCardFill,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      unawaited(
                                        ref
                                            .read(audioOutputProvider.notifier)
                                            .openBluetoothSettings(),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _ConnectConceptActionCard(
                                    key: const Key(
                                      'connect_system_output_btn',
                                    ),
                                    glyph: AudioOutputActionGlyph.systemOutput,
                                    title: 'System output',
                                    fg: fg,
                                    muted: muted,
                                    fill: softCardFill,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      unawaited(
                                        ref
                                            .read(audioOutputProvider.notifier)
                                            .openSystemOutputSwitcher(),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Seamless edge-to-edge Liquid Glass Done footer bar (reference style)
                    Divider(
                      height: 0.65,
                      thickness: 0.65,
                      color: hairline,
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: const Key('connect_device_done_btn'),
                        splashColor: fg.withAlpha(20),
                        highlightColor: fg.withAlpha(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop();
                        },
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: Center(
                            child: Text(
                              'Done',
                              style: context.text.titleMedium?.copyWith(
                                color: fg,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StageCircleNode extends StatelessWidget {
  const _StageCircleNode({
    required this.borderColor,
    required this.fillColor,
    required this.child,
  });

  final Color borderColor;
  final Color fillColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: fillColor,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Center(child: child),
    );
  }
}

class _ActiveDeviceEmblemStage extends StatefulWidget {
  const _ActiveDeviceEmblemStage({
    required this.form,
    required this.accent,
    required this.liveColor,
    required this.isPlaying,
    required this.isDark,
  });

  final AudioOutputVisualForm form;
  final Color accent;
  final Color liveColor;
  final bool isPlaying;
  final bool isDark;

  @override
  State<_ActiveDeviceEmblemStage> createState() =>
      _ActiveDeviceEmblemStageState();
}

class _ActiveDeviceEmblemStageState extends State<_ActiveDeviceEmblemStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (widget.isPlaying) {
      _pulseCtrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _ActiveDeviceEmblemStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat();
    } else if (!widget.isPlaying && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0.0;
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: 52,
        height: 52,
        child: AnimatedBuilder(
          animation: _pulseCtrl,
          builder: (_, child) {
            final p = _pulseCtrl.value;
            final eased = Curves.easeOutCubic.transform(p);
            final ringScale = 0.94 + 0.18 * eased;
            // Smooth bell fade-in and soft tail fade-out (no harsh pop at p=0)
            final envelope = math.sin(p * math.pi) * (1.0 - 0.35 * p);
            final ringAlpha = widget.isPlaying
                ? (envelope * (widget.isDark ? 92 : 68)).round().clamp(0, 255)
                : 0;
            return Stack(
              alignment: Alignment.center,
              children: [
                if (ringAlpha > 0)
                  Transform.scale(
                    scale: ringScale,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: widget.liveColor.withAlpha(ringAlpha),
                          width: 1.7,
                        ),
                      ),
                    ),
                  ),
                child!,
              ],
            );
          },
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: widget.liveColor.withAlpha(widget.isDark ? 16 : 12),
            shape: BoxShape.circle,
            border: Border.all(
              color: widget.liveColor.withAlpha(widget.isDark ? 195 : 165),
              width: 2.6,
            ),
          ),
          child: Center(
            child: AudioOutputDeviceSvg(
              form: widget.form,
              size: 21,
              color: widget.liveColor,
              accentOpacity: 0.2,
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _SelectableDeviceTile extends StatelessWidget {
  const _SelectableDeviceTile({
    super.key,
    required this.device,
    required this.fg,
    required this.muted,
    required this.hairline,
    required this.nodeFill,
    required this.onTap,
  });

  final AudioOutputDevice device;
  final Color fg;
  final Color muted;
  final Color hairline;
  final Color nodeFill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final form = AudioOutputVisualForm.detect(device);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        splashColor: fg.withAlpha(18),
        highlightColor: fg.withAlpha(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Row(
            children: [
              _StageCircleNode(
                borderColor: hairline,
                fillColor: nodeFill,
                child: AudioOutputDeviceSvg(
                  form: form,
                  size: 16,
                  color: fg,
                  accentOpacity: 0.16,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w500,
                        fontSize: 14.2,
                      ),
                    ),
                    if (device.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        device.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AudioOutputActionSvg(
                glyph: AudioOutputActionGlyph.switchRoute,
                size: 14,
                color: muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectConceptActionCard extends StatelessWidget {
  const _ConnectConceptActionCard({
    super.key,
    required this.glyph,
    required this.title,
    required this.fg,
    required this.muted,
    required this.fill,
    required this.onTap,
  });

  final AudioOutputActionGlyph glyph;
  final String title;
  final Color fg;
  final Color muted;
  final Color fill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        splashColor: fg.withAlpha(18),
        highlightColor: fg.withAlpha(10),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AudioOutputActionSvg(
                glyph: glyph,
                size: 15,
                color: muted,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w500,
                    fontSize: 12.5,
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

class _LiveBarsIndicator extends StatefulWidget {
  const _LiveBarsIndicator({
    required this.color,
    required this.animate,
  });

  final Color color;
  final bool animate;

  @override
  State<_LiveBarsIndicator> createState() => _LiveBarsIndicatorState();
}

class _LiveBarsIndicatorState extends State<_LiveBarsIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
    if (widget.animate) {
      _ctrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _LiveBarsIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.animate && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: 15,
        height: 12,
        child: CustomPaint(
          painter: _LiveBarsPainter(
            progress: _ctrl,
            color: widget.color,
            staticMode: !widget.animate,
          ),
        ),
      ),
    );
  }
}

class _LiveBarsPainter extends CustomPainter {
  _LiveBarsPainter({
    required this.progress,
    required this.color,
    required this.staticMode,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final bool staticMode;

  static const int _barCount = 4;
  static const List<double> _restFractions = [0.44, 0.88, 0.62, 0.76];
  static const List<double> _phaseOffsets = [0.0, 1.45, 2.95, 4.35];
  static const List<double> _harmonicOffsets = [0.8, 2.2, 3.9, 5.1];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    const barWidth = 2.3;
    final gap = (size.width - barWidth * _barCount) / (_barCount - 1);
    const radius = Radius.circular(barWidth / 2);
    final theta = progress.value * 2 * math.pi;

    for (var i = 0; i < _barCount; i++) {
      final double fraction;
      if (staticMode) {
        fraction = _restFractions[i];
      } else {
        final w1 = 0.5 + 0.5 * math.sin(theta + _phaseOffsets[i]);
        final w2 = 0.5 + 0.5 * math.sin(2 * theta + _harmonicOffsets[i]);
        fraction = (0.24 + 0.76 * (0.74 * w1 + 0.26 * w2)).clamp(0.24, 1.0);
      }

      final barHeight = (size.height * fraction).clamp(barWidth, size.height);
      final left = i * (barWidth + gap);
      final top = size.height - barHeight;

      canvas.drawRRect(
        RRect.fromLTRBR(left, top, left + barWidth, size.height, radius),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiveBarsPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.staticMode != staticMode ||
        oldDelegate.progress != progress;
  }
}

class _MicroStepButton extends StatelessWidget {
  const _MicroStepButton({
    super.key,
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withAlpha(16) : tokens.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark ? Colors.white.withAlpha(24) : tokens.border,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: SkiftTheme.mono(
              color: tokens.ink,
              size: 13,
              weight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating frosted glass HUD pill that appears briefly above all routes and
/// modal sheets whenever the user adjusts volume with physical hardware keys
/// while Precise Volume (±1%) is enabled.
class PreciseVolumeHudOverlay extends ConsumerStatefulWidget {
  const PreciseVolumeHudOverlay({super.key});

  @override
  ConsumerState<PreciseVolumeHudOverlay> createState() =>
      _PreciseVolumeHudOverlayState();
}

class _PreciseVolumeHudOverlayState
    extends ConsumerState<PreciseVolumeHudOverlay> {
  bool _visible = false;
  Timer? _hideTimer;

  void _triggerHud() {
    _hideTimer?.cancel();
    if (!_visible && mounted) {
      setState(() => _visible = true);
    }
    _hideTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) {
        setState(() => _visible = false);
      }
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      audioOutputProvider.select((s) => s.hardwareVolumeEventSeq),
      (prev, next) {
        if (prev != null && next > prev) {
          _triggerHud();
        }
      },
    );

    if (!_visible) {
      return const SizedBox.shrink();
    }

    final output = ref.watch(audioOutputProvider);
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = tokens.isMinimal ? tokens.ink : tokens.accent;
    final pct = output.displayVolumePercent;
    final norm = (pct / 100.0).clamp(0.0, 1.0);
    final glyph = pct <= 0
        ? AudioOutputActionGlyph.volumeMute
        : (pct < 50
            ? AudioOutputActionGlyph.volumeLow
            : AudioOutputActionGlyph.volumeHigh);

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: IgnorePointer(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: AnimatedOpacity(
                key: const Key('precise_volume_hud_pill'),
                opacity: _visible ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 160),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Container(
                        width: 212,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: (isDark
                                  ? const Color(0xFF14141A)
                                  : tokens.surface)
                              .withAlpha(232),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accent.withAlpha(isDark ? 120 : 95),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(isDark ? 110 : 32),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            AudioOutputActionSvg(
                              glyph: glyph,
                              size: 16,
                              color: pct <= 0 ? tokens.inkMuted : accent,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  height: 5,
                                  color: isDark
                                      ? Colors.white.withAlpha(26)
                                      : Colors.black.withAlpha(20),
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: norm,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: accent,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '$pct%',
                              key: const Key('precise_volume_hud_percent'),
                              style: SkiftTheme.mono(
                                color: tokens.ink,
                                size: 11.5,
                                weight: FontWeight.w800,
                              ).copyWith(decoration: TextDecoration.none),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
