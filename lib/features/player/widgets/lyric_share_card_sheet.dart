import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/models/media_track.dart';
import '../../../core/share/music_share_service.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_artwork.dart';

/// Visual style presets for the exported Lyric Share Card.
enum LyricCardTheme {
  albumAccent('Album Accent'),
  frostedGlass('Frosted Glass'),
  darkMinimal('Dark Minimal'),
  lightMinimal('Light Minimal');

  const LyricCardTheme(this.label);
  final String label;
}

/// Export aspect ratios for social posts vs. full-screen stories.
enum LyricCardAspectRatio {
  square('1:1', 'Square', 1.0, 1080, 1080),
  story('9:16', 'Story', 9.0 / 16.0, 1080, 1920);

  const LyricCardAspectRatio(
    this.shortLabel,
    this.label,
    this.ratio,
    this.exportWidth,
    this.exportHeight,
  );

  final String shortLabel;
  final String label;
  final double ratio;
  final int exportWidth;
  final int exportHeight;
}

/// Pure, deterministic helper managing consecutive multi-line lyric selection
/// (capped at [maxLines] = 4 consecutive valid lines).
class LyricSelectionHelper {
  LyricSelectionHelper._();

  static const int maxLines = 4;

  /// Computes the next ordered list of selected indices when the user taps
  /// [tappedIndex] among the ordered list of selectable [validIndices].
  ///
  /// - Tapping an unselected line adjacent to the current range extends the
  ///   range up to [maxLines].
  /// - Tapping the start or end of the current range shrinks it (returning
  ///   empty if it was the only selected line).
  /// - Tapping an interior line or a non-adjacent line (or a 5th line) cleanly
  ///   re-anchors selection to `[tappedIndex]`.
  static List<int> toggleIndex({
    required List<int> current,
    required int tappedIndex,
    required List<int> validIndices,
  }) {
    final tappedPos = validIndices.indexOf(tappedIndex);
    if (tappedPos < 0) return current;
    if (current.isEmpty) return <int>[tappedIndex];

    final startPos = validIndices.indexOf(current.first);
    final endPos = validIndices.indexOf(current.last);
    if (startPos < 0 || endPos < 0 || startPos > endPos) {
      return <int>[tappedIndex];
    }

    if (tappedPos == startPos && tappedPos == endPos) {
      return const <int>[];
    }
    if (tappedPos == startPos) {
      return validIndices.sublist(startPos + 1, endPos + 1);
    }
    if (tappedPos == endPos) {
      return validIndices.sublist(startPos, endPos);
    }
    if (tappedPos > startPos && tappedPos < endPos) {
      return <int>[tappedIndex];
    }

    final currentLen = endPos - startPos + 1;
    if (tappedPos == startPos - 1 && currentLen < maxLines) {
      return validIndices.sublist(tappedPos, endPos + 1);
    }
    if (tappedPos == endPos + 1 && currentLen < maxLines) {
      return validIndices.sublist(startPos, tappedPos + 1);
    }

    // Non-adjacent tap or attempting a 5th line: start fresh on tapped line.
    return <int>[tappedIndex];
  }

  /// Builds a clean PNG filename for a lyric card export.
  static String buildFileName(
    MediaTrack track,
    LyricCardAspectRatio aspect,
  ) {
    final raw = '${track.title}_${track.artist}_${aspect.label.toLowerCase()}'
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final slug =
        raw.isEmpty ? 'lyric_card' : raw.substring(0, math.min(raw.length, 44));
    final stamp = DateTime.now().millisecondsSinceEpoch % 1000000;
    return 'skift_${slug}_$stamp.png';
  }
}

/// Interactive floating Liquid Glass dialog displaying a live rounded-corner
/// (24dp) Lyric Share Card preview, theme & aspect ratio switchers, 1080px PNG
/// gallery save (`Pictures/Skift`), and native Android `ACTION_SEND` share.
class LyricShareCardSheet extends StatefulWidget {
  const LyricShareCardSheet({
    required this.track,
    required this.lines,
    this.initialAtmosphere,
    super.key,
  });

  final MediaTrack track;
  final List<String> lines;
  final CoverAtmosphere? initialAtmosphere;

  static Future<void> show(
    BuildContext context, {
    required MediaTrack track,
    required List<String> lines,
    CoverAtmosphere? initialAtmosphere,
  }) {
    final cleaned = lines
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .take(LyricSelectionHelper.maxLines)
        .toList(growable: false);
    if (cleaned.isEmpty) return Future<void>.value();

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss Lyric Card',
      barrierColor: Colors.black.withAlpha(22),
      transitionDuration: MinxM3ePlayerMotion.glassDuration,
      pageBuilder: (dialogContext, anim, secondaryAnim) {
        return SafeArea(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              child: Material(
                type: MaterialType.transparency,
                child: LyricShareCardSheet(
                  track: track,
                  lines: cleaned,
                  initialAtmosphere: initialAtmosphere,
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: MinxM3ePlayerMotion.glassDialogTransition,
    );
  }

  @override
  State<LyricShareCardSheet> createState() => _LyricShareCardSheetState();
}

class _LyricShareCardSheetState extends State<LyricShareCardSheet> {
  final GlobalKey _captureKey = GlobalKey();

  LyricCardTheme _theme = LyricCardTheme.albumAccent;
  LyricCardAspectRatio _aspect = LyricCardAspectRatio.square;
  bool _showLogo = false;
  late CoverAtmosphere _atmosphere;
  late CoverButtonPalette _palette;

  bool _busy = false;
  String? _statusMessage;
  bool _statusIsError = false;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
    _atmosphere = widget.initialAtmosphere ??
        CoverColorExtractor.peekCached(widget.track) ??
        CoverAtmosphere.defaultObsidian;
    _palette = _atmosphere.toButtonPalette();
    if (_atmosphere.isDefault) {
      unawaited(
        CoverColorExtractor.resolve(widget.track).then((resolved) {
          if (!mounted) return;
          setState(() {
            _atmosphere = resolved;
            _palette = resolved.toButtonPalette();
          });
        }),
      );
    }
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  void _showStatus(String message, {bool isError = false}) {
    _statusTimer?.cancel();
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
    _statusTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _statusMessage = null);
      }
    });
  }

  Future<Uint8List?> _captureHighResPng() async {
    final ro = _captureKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.hasSize || ro.size.isEmpty) {
      return null;
    }
    if (ro.debugNeedsPaint) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return null;
    }
    // Render strictly at 1080px output width (1080x1080 square or 1080x1920 story)
    // regardless of device DPR so exported cards are razor-sharp.
    final pixelRatio = (_aspect.exportWidth / ro.size.width).clamp(1.0, 8.0);
    final image = ro.toImageSync(pixelRatio: pixelRatio);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _onSaveImage() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    // Capture before toggling `_busy` so the RepaintBoundary is never dirtied
    // in the same frame prior to snapshot readback.
    final pngFuture = _captureHighResPng();
    setState(() => _busy = true);
    try {
      final png = await pngFuture;
      if (png == null || png.isEmpty) {
        if (mounted) _showStatus('Could not render lyric card.', isError: true);
        return;
      }
      final fileName =
          LyricSelectionHelper.buildFileName(widget.track, _aspect);
      final result = await MusicShareService.saveImageToGallery(
        bytes: png,
        fileName: fileName,
        album: 'Skift',
      );
      if (!mounted) return;
      if (result == ImageSaveResult.cancelled) return;
      _showStatus(
        switch (result) {
          ImageSaveResult.gallery => 'Saved to Pictures/Skift',
          ImageSaveResult.photos => 'Saved to Photos',
          ImageSaveResult.file => 'Lyric card saved',
          ImageSaveResult.download => 'Download started',
          ImageSaveResult.failed =>
            'Check storage and photo access, then try again.',
          ImageSaveResult.cancelled => '',
        },
        isError: result == ImageSaveResult.failed,
      );
    } catch (_) {
      if (mounted) {
        _showStatus('Failed to save lyric card.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onShareImage() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    final pngFuture = _captureHighResPng();
    setState(() => _busy = true);
    try {
      final png = await pngFuture;
      if (png == null || png.isEmpty) {
        if (mounted) _showStatus('Could not render lyric card.', isError: true);
        return;
      }
      final fileName =
          LyricSelectionHelper.buildFileName(widget.track, _aspect);
      if (!mounted) return;
      final caption =
          '"${widget.lines.join(' / ')}" — ${context.musicTitle(widget.track.title)} by ${context.musicArtist(widget.track.artist)}';
      final ok = await MusicShareService.shareImage(
        bytes: png,
        fileName: fileName,
        caption: caption,
        title: 'Share lyric card',
      );
      if (!mounted) return;
      if (!ok) {
        _showStatus('Share sheet unavailable on this device.', isError: true);
      }
    } catch (_) {
      if (mounted) {
        _showStatus('Could not open share sheet.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    final softCardFill =
        isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9);

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(400.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      340.0,
      math.min(math.min(usableH * 0.86, 740.0), usableH - 36.0),
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));

    final innerWidth = math.max(220.0, modalWidth - 36.0);
    final double previewW;
    final double previewH;
    if (_aspect == LyricCardAspectRatio.square) {
      final side =
          math.min(innerWidth, (maxModalHeight * 0.36).clamp(200.0, 252.0));
      previewW = side;
      previewH = side;
    } else {
      final h = (maxModalHeight * 0.44).clamp(240.0, 316.0);
      final w = math.min(innerWidth, h * _aspect.ratio);
      previewW = w;
      previewH = w / _aspect.ratio;
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          key: const Key('lyric_share_card_sheet'),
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
              filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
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
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Clean optically centered header matching ConnectDeviceSheet
                            SizedBox(
                              width: double.infinity,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Lyric Card',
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
                                    '${widget.lines.length} ${widget.lines.length == 1 ? 'line' : 'lines'} · ${_aspect.exportWidth}×${_aspect.exportHeight} PNG',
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
                            const SizedBox(height: 14),

                            // Live rounded-corner (24dp) preview wrapped in RepaintBoundary
                            Center(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 240),
                                curve: Curves.easeOutCubic,
                                width: previewW,
                                height: previewH,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black
                                          .withAlpha(isDark ? 110 : 38),
                                      blurRadius: 24,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: RepaintBoundary(
                                  key: _captureKey,
                                  child: LyricShareCardCanvas(
                                    track: widget.track,
                                    lines: widget.lines,
                                    theme: _theme,
                                    aspectRatio: _aspect,
                                    atmosphere: _atmosphere,
                                    palette: _palette,
                                    showLogo: _showLogo,
                                  ),
                                ),
                              ),
                            ),

                            if (_statusMessage != null) ...[
                              const SizedBox(height: 10),
                              Container(
                                key: const Key('lyric_card_status_banner'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: (_statusIsError
                                          ? tokens.danger
                                          : _palette.accent)
                                      .withAlpha(24),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: (_statusIsError
                                            ? tokens.danger
                                            : _palette.accent)
                                        .withAlpha(110),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      _statusIsError
                                          ? Icons.error_outline_rounded
                                          : Icons.check_rounded,
                                      size: 15,
                                      color: _statusIsError
                                          ? tokens.danger
                                          : _palette.accent,
                                    ),
                                    const SizedBox(width: 7),
                                    Flexible(
                                      child: Text(
                                        _statusMessage!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.bodySmall?.copyWith(
                                          color: _statusIsError
                                              ? tokens.danger
                                              : fg,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],

                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Divider(
                                height: 0.65,
                                thickness: 0.65,
                                color: hairline,
                              ),
                            ),

                            // Section Header + Aspect Ratio Switcher
                            Row(
                              children: [
                                Text(
                                  'STYLE & FORMAT',
                                  style: SkiftTheme.mono(
                                    color: muted,
                                    size: 10.5,
                                    weight: FontWeight.w600,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                                const Spacer(),
                                _AspectRatioToggle(
                                  selected: _aspect,
                                  accent: _palette.accent,
                                  onAccent: _palette.onAccent,
                                  fill: softCardFill,
                                  borderColor: hairline,
                                  mutedColor: muted,
                                  onChanged: (next) {
                                    HapticFeedback.selectionClick();
                                    setState(() => _aspect = next);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // 4-up Miniature Visual Theme Tiles
                            Row(
                              children: [
                                for (final option in LyricCardTheme.values) ...[
                                  if (option != LyricCardTheme.values.first)
                                    const SizedBox(width: 8),
                                  Expanded(
                                    child: _ThemeStyleTile(
                                      key: Key(
                                        'lyric_card_theme_${option.name}',
                                      ),
                                      theme: option,
                                      selected: _theme == option,
                                      atmosphere: _atmosphere,
                                      palette: _palette,
                                      fg: fg,
                                      muted: muted,
                                      fill: softCardFill,
                                      borderColor: hairline,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _theme = option);
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Show/Hide Skift Full-Text Logo toggle (hidden by default)
                            GestureDetector(
                              key: const Key('lyric_card_logo_toggle_row'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _showLogo = !_showLogo);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: softCardFill,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: hairline,
                                    width: 0.75,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    // Optically align the monoline wordmark's lower-weighted
                                    // baseline (y=160..377 in 382 viewBox) with the text baseline.
                                    Transform.translate(
                                      offset: const Offset(0, -3.0),
                                      child: SvgPicture.asset(
                                        isDark
                                            ? SkiftThemeTokens
                                                .headerLogoWhiteAsset
                                            : SkiftThemeTokens
                                                .headerLogoBlackAsset,
                                        height: 15,
                                        colorFilter: ColorFilter.mode(
                                          _showLogo ? fg : muted,
                                          BlendMode.srcIn,
                                        ),
                                        excludeFromSemantics: true,
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        'Show Skift logo',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            context.text.bodyMedium?.copyWith(
                                          color: fg,
                                          fontWeight: FontWeight.w500,
                                          fontSize: 13,
                                          height: 1.1,
                                        ),
                                      ),
                                    ),
                                    _CompactGlassSwitch(
                                      key: const Key('lyric_card_logo_switch'),
                                      value: _showLogo,
                                      activeColor: _palette.accent,
                                      isDark: isDark,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Save Image & Direct Share Action Tiles
                            Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    key: const Key('lyric_card_save_button'),
                                    onTap: _busy ? null : _onSaveImage,
                                    child: AnimatedOpacity(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      opacity: _busy ? 0.6 : 1.0,
                                      child: Container(
                                        height: 46,
                                        decoration: BoxDecoration(
                                          color: softCardFill,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: hairline,
                                            width: 0.75,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.download_rounded,
                                              size: 16,
                                              color: fg,
                                            ),
                                            const SizedBox(width: 7),
                                            Text(
                                              'Save Image',
                                              style: context.text.labelLarge
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: -0.15,
                                                color: fg,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: GestureDetector(
                                    key: const Key('lyric_card_share_button'),
                                    onTap: _busy ? null : _onShareImage,
                                    child: AnimatedOpacity(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      opacity: _busy ? 0.6 : 1.0,
                                      child: Container(
                                        height: 46,
                                        decoration: BoxDecoration(
                                          color: _palette.accent,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (_busy)
                                              SizedBox(
                                                width: 15,
                                                height: 15,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.0,
                                                  color: _palette.onAccent,
                                                ),
                                              )
                                            else
                                              Icon(
                                                Icons.ios_share_rounded,
                                                size: 16,
                                                color: _palette.onAccent,
                                              ),
                                            const SizedBox(width: 7),
                                            Text(
                                              'Share',
                                              style: context.text.labelLarge
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: -0.15,
                                                color: _palette.onAccent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Seamless edge-to-edge Liquid Glass Done footer bar matching ConnectDeviceSheet
                    Divider(
                      height: 0.65,
                      thickness: 0.65,
                      color: hairline,
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: const Key('lyric_card_close_button'),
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

/// Pure, self-contained Lyric Share Card visual layout rendered both for the
/// live 24dp preview and for 1080px high-DPI PNG capture.
class LyricShareCardCanvas extends StatelessWidget {
  const LyricShareCardCanvas({
    required this.track,
    required this.lines,
    required this.theme,
    required this.aspectRatio,
    required this.atmosphere,
    required this.palette,
    this.showLogo = false,
    super.key,
  });

  final MediaTrack track;
  final List<String> lines;
  final LyricCardTheme theme;
  final LyricCardAspectRatio aspectRatio;
  final CoverAtmosphere atmosphere;
  final CoverButtonPalette palette;
  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    final isStory = aspectRatio == LyricCardAspectRatio.story;
    final totalChars = lines.fold<int>(0, (sum, l) => sum + l.length);
    final baseFont = switch (lines.length) {
      1 => totalChars > 48 ? 20.0 : 24.0,
      2 => totalChars > 84 ? 17.5 : 21.0,
      3 => totalChars > 120 ? 15.5 : 18.0,
      _ => totalChars > 145 ? 14.2 : 16.2,
    };
    final fontSize = isStory ? baseFont * 0.84 : baseFont;

    final Color quoteColor;
    final Color lyricColor;
    final Color titleColor;
    final Color artistColor;
    final Color watermarkText;
    final Color borderColor;
    final Widget background;

    switch (theme) {
      case LyricCardTheme.albumAccent:
        quoteColor = palette.accent;
        lyricColor = palette.primaryText;
        titleColor = palette.primaryText;
        artistColor = palette.secondaryText.withAlpha(232);
        watermarkText = palette.primaryText.withAlpha(224);
        borderColor = palette.accent.withAlpha(76);
        background = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(atmosphere.darkTop, palette.accent, 0.24)!,
                atmosphere.darkMid,
                palette.scrimBottom,
              ],
              stops: const [0.0, 0.52, 1.0],
            ),
          ),
          child: Align(
            alignment: Alignment.topRight,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    palette.accent.withAlpha(72),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        );
      case LyricCardTheme.frostedGlass:
        quoteColor = palette.accent;
        lyricColor = Colors.white;
        titleColor = Colors.white;
        artistColor = Colors.white.withAlpha(216);
        watermarkText = Colors.white.withAlpha(232);
        borderColor = Colors.white.withAlpha(56);
        background = Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: palette.scrimBottom),
            ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: 26,
                sigmaY: 26,
                tileMode: ui.TileMode.clamp,
              ),
              child: FittedBox(
                fit: BoxFit.cover,
                child: TrackArtwork(
                  imageUrl: track.artworkUrl,
                  localPath: track.localCoverPath,
                  seed: track.accentSeed,
                  size: 320,
                  radius: 0,
                  isLive: track.isLive,
                  disableOuterClip: true,
                  disableFade: true,
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    palette.scrimBottom.withAlpha(156),
                    palette.scrimBottom.withAlpha(196),
                    palette.scrimBottom.withAlpha(232),
                  ],
                ),
              ),
            ),
          ],
        );
      case LyricCardTheme.darkMinimal:
        quoteColor = palette.accent;
        lyricColor = const Color(0xFFF6F6F9);
        titleColor = const Color(0xFFF6F6F9);
        artistColor = const Color(0xFFB4B6C2);
        watermarkText = const Color(0xFFE6E8F0);
        borderColor = Colors.white.withAlpha(26);
        background = const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF14151C),
                Color(0xFF0B0C10),
              ],
            ),
          ),
        );
      case LyricCardTheme.lightMinimal:
        quoteColor = palette.accentLight;
        lyricColor = const Color(0xFF14151A);
        titleColor = const Color(0xFF14151A);
        artistColor = const Color(0xFF565864);
        watermarkText = const Color(0xFF1E2028);
        borderColor = Colors.black.withAlpha(22);
        background = const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFBF9F5),
                Color(0xFFEEEAE2),
              ],
            ),
          ),
        );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: background),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isStory ? 18 : 22,
                  isStory ? 28 : 22,
                  isStory ? 18 : 22,
                  isStory ? 22 : 18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Subtle quotation flourish
                    Icon(
                      Icons.format_quote_rounded,
                      size: isStory ? 28 : 24,
                      color: quoteColor.withAlpha(210),
                    ),
                    const SizedBox(height: 8),

                    // Centered bold high-contrast lyric lines
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) => Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              width: constraints.maxWidth,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (var i = 0; i < lines.length; i++) ...[
                                    if (i > 0)
                                      SizedBox(height: isStory ? 9 : 8),
                                    Text(
                                      lines[i],
                                      maxLines: lines.length >= 3 ? 2 : 3,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          context.text.headlineSmall?.copyWith(
                                        fontSize: fontSize,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.45,
                                        height: 1.24,
                                        color: lyricColor,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Clean footer: cover thumbnail + title/artist + subtle watermark
                    Row(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlpha(64),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: TrackArtwork(
                            imageUrl: track.artworkUrl,
                            localPath: track.localCoverPath,
                            seed: track.accentSeed,
                            size: isStory ? 38 : 40,
                            radius: 10,
                            isLive: track.isLive,
                            disableFade: true,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                context.musicTitle(track.title),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.titleSmall?.copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: titleColor,
                                ),
                              ),
                              const SizedBox(height: 1.5),
                              Text(
                                context.musicArtist(track.artist),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: artistColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (showLogo) ...[
                          const SizedBox(width: 8),
                          SvgPicture.asset(
                            theme == LyricCardTheme.lightMinimal
                                ? SkiftThemeTokens.headerLogoBlackAsset
                                : SkiftThemeTokens.headerLogoWhiteAsset,
                            key: const Key('lyric_card_logo_wordmark'),
                            height: isStory ? 14 : 16,
                            colorFilter: ColorFilter.mode(
                              watermarkText,
                              BlendMode.srcIn,
                            ),
                            semanticsLabel: 'Skift',
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactGlassSwitch extends StatelessWidget {
  const _CompactGlassSwitch({
    required this.value,
    required this.activeColor,
    required this.isDark,
    super.key,
  });

  final bool value;
  final Color activeColor;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final trackColor = value
        ? activeColor
        : (isDark ? Colors.white.withAlpha(36) : Colors.black.withAlpha(26));
    final thumbColor = value
        ? (ThemeData.estimateBrightnessForColor(activeColor) == Brightness.dark
            ? Colors.white
            : const Color(0xFF101218))
        : (isDark ? Colors.white.withAlpha(220) : Colors.white);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: 44,
      height: 22,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 24,
          height: 18,
          decoration: BoxDecoration(
            color: thumbColor,
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(46),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AspectRatioToggle extends StatelessWidget {
  const _AspectRatioToggle({
    required this.selected,
    required this.accent,
    required this.onAccent,
    required this.fill,
    required this.borderColor,
    required this.mutedColor,
    required this.onChanged,
  });

  final LyricCardAspectRatio selected;
  final Color accent;
  final Color onAccent;
  final Color fill;
  final Color borderColor;
  final Color mutedColor;
  final ValueChanged<LyricCardAspectRatio> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('lyric_card_aspect_toggle'),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 0.75),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final ratio in LyricCardAspectRatio.values)
            GestureDetector(
              key: Key('lyric_card_aspect_${ratio.name}'),
              onTap: () => onChanged(ratio),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: selected == ratio ? accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      ratio == LyricCardAspectRatio.square
                          ? Icons.crop_square_rounded
                          : Icons.crop_portrait_rounded,
                      size: 13,
                      color: selected == ratio ? onAccent : mutedColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      ratio.shortLabel,
                      style: SkiftTheme.mono(
                        color: selected == ratio ? onAccent : mutedColor,
                        size: 10,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThemeStyleTile extends StatelessWidget {
  const _ThemeStyleTile({
    required this.theme,
    required this.selected,
    required this.atmosphere,
    required this.palette,
    required this.fg,
    required this.muted,
    required this.fill,
    required this.borderColor,
    required this.onTap,
    super.key,
  });

  final LyricCardTheme theme;
  final bool selected;
  final CoverAtmosphere atmosphere;
  final CoverButtonPalette palette;
  final Color fg;
  final Color muted;
  final Color fill;
  final Color borderColor;
  final VoidCallback onTap;

  String get _shortLabel => switch (theme) {
        LyricCardTheme.albumAccent => 'Accent',
        LyricCardTheme.frostedGlass => 'Frosted',
        LyricCardTheme.darkMinimal => 'Dark',
        LyricCardTheme.lightMinimal => 'Light',
      };

  List<Color> _previewGradient() => switch (theme) {
        LyricCardTheme.albumAccent => [
            Color.lerp(atmosphere.darkTop, palette.accent, 0.38)!,
            palette.scrimBottom,
          ],
        LyricCardTheme.frostedGlass => [
            palette.accent.withAlpha(140),
            atmosphere.darkMid,
          ],
        LyricCardTheme.darkMinimal => const [
            Color(0xFF1A1B24),
            Color(0xFF0A0B0F),
          ],
        LyricCardTheme.lightMinimal => const [
            Color(0xFFFBF9F5),
            Color(0xFFE7E2D8),
          ],
      };

  Color _miniLineColor() => switch (theme) {
        LyricCardTheme.lightMinimal => const Color(0xFF1C1D24),
        _ => Colors.white,
      };

  @override
  Widget build(BuildContext context) {
    final lineColor = _miniLineColor();
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: selected ? palette.accent.withAlpha(28) : fill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? palette.accent : borderColor,
            width: selected ? 1.3 : 0.75,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 30,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _previewGradient(),
                ),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: theme == LyricCardTheme.lightMinimal
                      ? Colors.black.withAlpha(22)
                      : Colors.white.withAlpha(26),
                  width: 0.7,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    height: 3.5,
                    width: 28,
                    decoration: BoxDecoration(
                      color: lineColor.withAlpha(220),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 3.5),
                  Container(
                    height: 3.0,
                    width: 18,
                    decoration: BoxDecoration(
                      color: theme == LyricCardTheme.albumAccent
                          ? palette.accent
                          : lineColor.withAlpha(135),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(
              _shortLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? fg : muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
