import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/models/lyrics_document.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import 'lyric_share_card_sheet.dart';
import 'lyric_tools_page.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/track_artwork.dart';
import 'kinetic_lyrics_clock.dart';
import 'mixify_track_fade.dart';

// Share fixed Gaussian filters so scrolling and karaoke ticks never animate
// the kernel. Rows beyond the last depth retain the same filter across lines.
final _inactiveBlurs = [
  for (final (sigma, alpha) in const [
    (0.85, 156),
    (1.5, 136),
    (2.15, 120),
    (2.75, 108),
  ])
    (
      filter: ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: ui.TileMode.decal,
      ),
      alpha: alpha,
    ),
];

const double _kDefaultEstimatedLineHeight = 56.0;

/// Smooth top/bottom fade mask for Mixify lyrics that reaches strict zero alpha
/// across the final 3.5% before the scroll viewport's clip edge so clipped
/// lyric ascenders can never leave a horizontal sliver above the duration bar.
const List<Color> _kLyricsEdgeMaskColors = <Color>[
  Colors.transparent,
  Colors.transparent,
  Color(0x55000000),
  Color(0xCC000000),
  Colors.black,
  Colors.black,
  Color(0xCC000000),
  Color(0x66000000),
  Color(0x1F000000),
  Colors.transparent,
  Colors.transparent,
];

const List<double> _kLyricsEdgeMaskStops = <double>[
  0.0,
  0.015,
  0.045,
  0.075,
  0.11,
  0.76,
  0.82,
  0.88,
  0.93,
  0.965,
  1.0,
];

/// Mixify's dedicated Apple Music-style in-player Lyrics view:
/// - Compact top bar with mini rounded artwork, Title/Artist, and More pill.
/// - Full-height auto-scrolling synced lyrics with depth-of-field blur on
///   inactive lines, luminous 60/120fps active karaoke sweep via
///   [KineticLyricsClock], tap-to-seek, and smooth top/bottom fade masks.
class MixifyAppleLyricsStage extends ConsumerStatefulWidget {
  const MixifyAppleLyricsStage({
    required this.track,
    required this.positionListenable,
    required this.onSeek,
    required this.onOpenMore,
    required this.onOpenArtist,
    this.showHeader = true,
    this.compact = false,
    this.fade,
    this.adaptiveThemeEnabled = false,
    this.atmosphere = CoverAtmosphere.defaultObsidian,
    this.oldPalette,
    this.newPalette,
    this.morphProgress,
    this.inkColor,
    super.key,
  });

  final MediaTrack track;
  final TrackCrossfade? fade;
  final bool adaptiveThemeEnabled;
  final CoverAtmosphere atmosphere;
  final CoverButtonPalette? oldPalette;
  final CoverButtonPalette? newPalette;
  final ValueListenable<double>? morphProgress;
  final Color? inkColor;
  final ValueListenable<Duration> positionListenable;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onOpenMore;
  final VoidCallback onOpenArtist;
  final bool showHeader;
  final bool compact;

  @override
  ConsumerState<MixifyAppleLyricsStage> createState() =>
      _MixifyAppleLyricsStageState();
}

class _MixifyAppleLyricsStageState extends ConsumerState<MixifyAppleLyricsStage>
    with SingleTickerProviderStateMixin {
  ScrollController? _scroll;

  // Seed a newly attached list near the current line when opening mid-song.
  // The existing measured-height pass still aligns the active line exactly.
  ScrollController get _scrollCtrl => _scroll ??= ScrollController(
        initialScrollOffset: math.max(0, _clock.lineIndex.value - 3) *
            _kDefaultEstimatedLineHeight,
      );
  final Map<int, GlobalKey> _lineKeys = <int, GlobalKey>{};
  final Map<int, double> _measuredHeights = <int, double>{};
  final ValueNotifier<bool> _userScrollingNotifier = ValueNotifier<bool>(false);

  late final KineticLyricsClock _clock;
  List<LyricLine> _syncedLines = const <LyricLine>[];
  bool _reduceMotion = false;
  bool _deactivated = false;
  int _lastScrolledIdx = -2;
  int _scrollRequestToken = 0;
  Timer? _resumeAutoScrollTimer;
  bool _selectionMode = false;
  List<int> _selectedIndices = const <int>[];

  @override
  void initState() {
    super.initState();
    _clock = KineticLyricsClock(this);
    _clock.lineIndex.addListener(_onActiveLineChanged);
  }

  @override
  void activate() {
    super.activate();
    _deactivated = false;
    _clock.bind(widget.positionListenable, visible: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _deactivated = false;
    _clock.bind(widget.positionListenable, visible: true);
  }

  @override
  void didUpdateWidget(covariant MixifyAppleLyricsStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.positionListenable != widget.positionListenable) {
      _clock.bind(widget.positionListenable, visible: !_deactivated);
    }
    if (oldWidget.track.id != widget.track.id) {
      _resetForNewTrack();
    }
  }

  void _resetForNewTrack() {
    _lineKeys.clear();
    _measuredHeights.clear();
    _syncedLines = const <LyricLine>[];
    _lastScrolledIdx = -2;
    _scrollRequestToken++;
    _userScrollingNotifier.value = false;
    _resumeAutoScrollTimer?.cancel();
    _resumeAutoScrollTimer = null;
    _selectionMode = false;
    _selectedIndices = const <int>[];
    _clock.configure(const <LyricLine>[], offsetMs: 0);
    _clock.setRunning(false);
    if (_scroll?.hasClients ?? false) {
      _scrollCtrl.jumpTo(0);
    }
  }

  @override
  void deactivate() {
    _deactivated = true;
    _resumeAutoScrollTimer?.cancel();
    _resumeAutoScrollTimer = null;
    _scrollRequestToken++;
    _clock.bind(widget.positionListenable, visible: false);
    _clock.setRunning(false);
    super.deactivate();
  }

  @override
  void dispose() {
    _deactivated = true;
    _resumeAutoScrollTimer?.cancel();
    _resumeAutoScrollTimer = null;
    _scrollRequestToken++;
    _clock.lineIndex.removeListener(_onActiveLineChanged);
    _clock.dispose();
    _userScrollingNotifier.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  void _onActiveLineChanged() {
    if (!mounted || _deactivated) return;
    _scheduleScrollToActive(_clock.lineIndex.value, _reduceMotion);
  }

  void _captureMountedLineHeights() {
    for (final entry in _lineKeys.entries) {
      final ro = entry.value.currentContext?.findRenderObject();
      if (ro is RenderBox && ro.attached && ro.hasSize && ro.size.height > 0) {
        _measuredHeights[entry.key] = ro.size.height;
      }
    }
  }

  double _averageLineHeight() {
    if (_measuredHeights.isEmpty) return _kDefaultEstimatedLineHeight;
    var sum = 0.0;
    for (final h in _measuredHeights.values) {
      sum += h;
    }
    return (sum / _measuredHeights.length).clamp(32.0, 180.0);
  }

  double _estimateOffsetForLine(int idx) {
    final avg = _averageLineHeight();
    var y = 34.0; // matches top padding of ListView.builder
    for (var i = 0; i < idx; i++) {
      y += _measuredHeights[i] ?? avg;
    }
    return y;
  }

  void _scheduleScrollToActive(int idx, bool reduceMotion) {
    if (_selectionMode ||
        _userScrollingNotifier.value ||
        idx < 0 ||
        idx == _lastScrolledIdx) {
      return;
    }
    _lastScrolledIdx = idx;
    final token = ++_scrollRequestToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToLine(
        idx,
        reduceMotion: reduceMotion,
        token: token,
        remainingHops: 3,
        wasFarJump: false,
      );
    });
  }

  void _scrollToLine(
    int idx, {
    required bool reduceMotion,
    required int token,
    required int remainingHops,
    required bool wasFarJump,
  }) {
    if (!mounted ||
        _deactivated ||
        _selectionMode ||
        _userScrollingNotifier.value ||
        token != _scrollRequestToken ||
        !_scrollCtrl.hasClients) {
      return;
    }
    _captureMountedLineHeights();

    final ctx = _lineKeys[idx]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.28,
        duration: reduceMotion
            ? Duration.zero
            : Duration(milliseconds: wasFarJump ? 220 : 460),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    if (remainingHops <= 0) return;

    // Target line is off-screen in the lazy ListView.builder (e.g., large seek
    // from line 0 to line 80+): estimate its offset, jump so it mounts, then
    // refine cleanly with Scrollable.ensureVisible on the next frame.
    final pos = _scrollCtrl.position;
    final viewportH = pos.viewportDimension;
    var targetOffset = (_estimateOffsetForLine(idx) - viewportH * 0.28)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);

    // If we already hopped once and still missed (e.g., many multi-line rows),
    // bias monotonically past the furthest mounted index toward `idx`.
    if (wasFarJump && _lineKeys.isNotEmpty) {
      int? minMounted;
      int? maxMounted;
      for (final entry in _lineKeys.entries) {
        if (entry.value.currentContext == null) continue;
        final k = entry.key;
        if (minMounted == null || k < minMounted) minMounted = k;
        if (maxMounted == null || k > maxMounted) maxMounted = k;
      }
      final avg = _averageLineHeight();
      if (maxMounted != null && idx > maxMounted) {
        targetOffset = (pos.pixels + (idx - maxMounted) * avg)
            .clamp(pos.minScrollExtent, pos.maxScrollExtent);
      } else if (minMounted != null && idx < minMounted) {
        targetOffset = (pos.pixels - (minMounted - idx) * avg)
            .clamp(pos.minScrollExtent, pos.maxScrollExtent);
      }
    }

    if ((targetOffset - pos.pixels).abs() < 1.0 && wasFarJump) {
      return;
    }
    _scrollCtrl.jumpTo(targetOffset);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToLine(
        idx,
        reduceMotion: reduceMotion,
        token: token,
        remainingHops: remainingHops - 1,
        wasFarJump: true,
      );
    });
  }

  void _onUserScrollStart() {
    _userScrollingNotifier.value = true;
    _resumeAutoScrollTimer?.cancel();
    _resumeAutoScrollTimer = null;
  }

  void _onUserScrollEnd() {
    _resumeAutoScrollTimer?.cancel();
    _resumeAutoScrollTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && !_deactivated) {
        _userScrollingNotifier.value = false;
        _lastScrolledIdx = -2;
        _scheduleScrollToActive(_clock.lineIndex.value, _reduceMotion);
      }
    });
  }

  List<int> _validSyncedIndices(List<LyricLine> lines) {
    final result = <int>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (!line.isInstrumental && line.text.trim().isNotEmpty) {
        result.add(i);
      }
    }
    return result;
  }

  List<String> _plainRows(LyricsDocument? doc) {
    if (doc == null) return const <String>[];
    final raw = doc.plainLyrics.trim();
    if (raw.isEmpty) return const <String>[];
    return raw
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);
  }

  void _enterSelectionMode({
    required List<int> validIndices,
    required bool hasSynced,
    int? anchorIndex,
  }) {
    if (validIndices.isEmpty) return;
    final int initial;
    if (anchorIndex != null && validIndices.contains(anchorIndex)) {
      initial = anchorIndex;
    } else if (hasSynced && validIndices.contains(_clock.lineIndex.value)) {
      initial = _clock.lineIndex.value;
    } else {
      initial = validIndices.first;
    }
    HapticFeedback.mediumImpact();
    _resumeAutoScrollTimer?.cancel();
    _resumeAutoScrollTimer = null;
    if (_scrollCtrl.hasClients &&
        _scrollCtrl.position.isScrollingNotifier.value) {
      _scrollCtrl.jumpTo(_scrollCtrl.offset);
    }
    setState(() {
      _selectionMode = true;
      _selectedIndices = <int>[initial];
    });
  }

  void _toggleSelectedLine({
    required int index,
    required List<int> validIndices,
  }) {
    final next = LyricSelectionHelper.toggleIndex(
      current: _selectedIndices,
      tappedIndex: index,
      validIndices: validIndices,
    );
    HapticFeedback.selectionClick();
    setState(() {
      _selectedIndices = next;
      if (next.isEmpty) {
        _selectionMode = false;
      }
    });
  }

  void _exitSelectionMode() {
    if (!_selectionMode && _selectedIndices.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectionMode = false;
      _selectedIndices = const <int>[];
      _lastScrolledIdx = -2;
    });
    _scheduleScrollToActive(_clock.lineIndex.value, _reduceMotion);
  }

  Future<void> _openShareCardSheet({
    required bool hasSynced,
    required List<LyricLine> syncedLines,
    required List<String> plainRows,
  }) async {
    final texts = <String>[
      for (final idx in _selectedIndices)
        if (hasSynced)
          if (idx >= 0 && idx < syncedLines.length)
            syncedLines[idx].text.trim()
          else
            ''
        else if (idx >= 0 && idx < plainRows.length)
          plainRows[idx].trim(),
    ].where((s) => s.isNotEmpty).toList(growable: false);
    if (texts.isEmpty) return;

    HapticFeedback.mediumImpact();
    await LyricShareCardSheet.show(
      context,
      track: widget.track,
      lines: texts,
    );
    if (mounted) {
      setState(() {
        _selectionMode = false;
        _selectedIndices = const <int>[];
        _lastScrolledIdx = -2;
      });
      _scheduleScrollToActive(_clock.lineIndex.value, _reduceMotion);
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final lyricsAsync = ref.watch(activeTrackLyricsProvider(track));
    final lyricsDoc = lyricsAsync.valueOrNull;
    final offsetMs = ref.watch(
          lyricsOffsetMapProvider.select((m) => m[track.id] ?? 0),
        ) +
        (lyricsDoc?.offsetMs ?? 0);
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final isPlaying = ref.watch(
      audioControllerProvider.select((s) => s.isPlaying),
    );
    _reduceMotion = reduceMotion;

    final hasSynced = lyricsDoc != null && lyricsDoc.syncedLines.isNotEmpty;
    if (hasSynced) {
      final nextLines = lyricsDoc.syncedLines;
      if (!identical(_syncedLines, nextLines)) {
        _lineKeys.clear();
        _measuredHeights.clear();
        _lastScrolledIdx = -2;
        _syncedLines = nextLines;
      }
      _clock.bind(widget.positionListenable, visible: !_deactivated);
      _clock.configure(nextLines, offsetMs: offsetMs);
      _clock.setRunning(isPlaying);
      _scheduleScrollToActive(_clock.lineIndex.value, reduceMotion);
    } else {
      if (_syncedLines.isNotEmpty) {
        _lineKeys.clear();
        _measuredHeights.clear();
        _lastScrolledIdx = -2;
        _syncedLines = const <LyricLine>[];
      }
      _clock.configure(const <LyricLine>[], offsetMs: 0);
      _clock.setRunning(false);
    }

    final resolvedNewPalette =
        widget.newPalette ?? widget.atmosphere.toButtonPalette();
    final resolvedOldPalette = widget.oldPalette ?? resolvedNewPalette;
    final plainRows = hasSynced ? const <String>[] : _plainRows(lyricsDoc);
    final selectableIndices = hasSynced
        ? _validSyncedIndices(lyricsDoc.syncedLines)
        : List<int>.generate(plainRows.length, (i) => i, growable: false);
    final canShareLyrics = selectableIndices.isNotEmpty;

    Widget buildStage(double morphT) {
      final palette = widget.adaptiveThemeEnabled
          ? CoverButtonPalette.lerp(resolvedOldPalette, resolvedNewPalette, morphT)
          : null;
      final lyricInk = palette?.primaryText ?? Colors.white;
      final artistInk = palette?.secondaryText ?? Colors.white;
      final iconInk = palette?.ink ?? Colors.white;
      final surfaceInk = palette?.surface ?? Colors.white;
      final shareAccent = palette?.accent ?? context.tokens.accent;

      return Column(
      key: const Key('mixify_apple_lyrics_stage'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Apple Music Compact Mini-Cover Header (isolated in RepaintBoundary
        //    so MarqueeText ticks never invalidate the lyrics scroller)
        if (widget.showHeader)
          RepaintBoundary(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 10),
            child: Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(90),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: MixifyTrackFade(
                    trackId: track.id,
                    fade: widget.fade,
                    backdrop: true,
                    enabled: !_reduceMotion,
                    inkColor: widget.inkColor ??
                        (widget.adaptiveThemeEnabled
                            ? resolvedNewPalette.accent
                            : null),
                    child: TrackArtwork(
                      imageUrl: track.artworkUrl,
                      localPath: track.localCoverPath,
                      seed: track.accentSeed,
                      size: 46,
                      radius: 10,
                      isLive: track.isLive,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: MixifyTrackFade(
                    trackId: track.id,
                    fade: widget.fade,
                    enabled: !_reduceMotion,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MarqueeText(
                          context.musicTitle(track.title),
                          style: context.text.titleMedium?.copyWith(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.25,
                            color: lyricInk,
                          ),
                        ),
                        const SizedBox(height: 1.5),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onOpenArtist,
                          child: MarqueeText(
                            context.musicArtist(track.artist),
                            velocityPxPerSec: 28,
                            style: context.text.bodySmall?.copyWith(
                              fontSize: 13.2,
                              fontWeight: FontWeight.w500,
                              color: artistInk.withAlpha(232),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (lyricsDoc != null)
                  IconButton(
                    tooltip: 'Lyric tools',
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 34, height: 34),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.manage_search_rounded,
                      size: 21,
                      color: iconInk,
                    ),
                    onPressed: () => LyricToolsPage.show(
                      context,
                      track,
                      document: lyricsDoc,
                      offsetMs: offsetMs,
                    ),
                  ),
                if (canShareLyrics)
                  IconButton(
                    key: const Key('mixify_lyrics_share_button'),
                    tooltip:
                        _selectionMode ? 'Cancel selection' : 'Share lyrics',
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 34, height: 34),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      _selectionMode
                          ? Icons.close_rounded
                          : Icons.ios_share_rounded,
                      size: 19,
                      color: _selectionMode ? shareAccent : iconInk,
                    ),
                    onPressed: () {
                      if (_selectionMode) {
                        _exitSelectionMode();
                      } else {
                        _enterSelectionMode(
                          validIndices: selectableIndices,
                          hasSynced: hasSynced,
                        );
                      }
                    },
                  ),
                const SizedBox(width: 6),
                GestureDetector(
                  key: const Key('mixify_lyrics_more_button'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onOpenMore();
                  },
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: widget.adaptiveThemeEnabled
                          ? surfaceInk.withAlpha(142)
                          : Colors.white.withAlpha(36),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.more_horiz_rounded,
                      size: 18,
                      color: iconInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // 2. Full-Height Apple Music Depth-Blurred Lyrics Scroller + Share Bar
        Expanded(
          child: Stack(
            children: [
              ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: _kLyricsEdgeMaskColors,
                  stops: _kLyricsEdgeMaskStops,
                ).createShader(bounds),
                child: lyricsAsync.isLoading && lyricsDoc == null
                    ? Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: lyricInk.withAlpha(196),
                          ),
                        ),
                      )
                    : hasSynced
                        ? _buildSyncedScroller(
                            lines: lyricsDoc.syncedLines,
                            validIndices: selectableIndices,
                            reduceMotion: reduceMotion,
                            lyricInk: lyricInk,
                            accentColor: shareAccent,
                          )
                        : plainRows.isNotEmpty
                            ? _buildPlainLyrics(
                                plainRows,
                                validIndices: selectableIndices,
                                lyricInk: lyricInk,
                                accentColor: shareAccent,
                              )
                            : Center(
                                child: Text(
                                  'No lyrics available',
                                  style: context.text.titleMedium?.copyWith(
                                    color: lyricInk.withAlpha(182),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
              ),
              if (!widget.showHeader && canShareLyrics)
                Positioned(
                  top: 6,
                  right: 8,
                  child: GestureDetector(
                    key: const Key('mixify_lyrics_share_button'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (_selectionMode) {
                        _exitSelectionMode();
                      } else {
                        _enterSelectionMode(
                          validIndices: selectableIndices,
                          hasSynced: hasSynced,
                        );
                      }
                    },
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _selectionMode
                            ? shareAccent.withAlpha(56)
                            : (widget.adaptiveThemeEnabled
                                ? surfaceInk.withAlpha(142)
                                : Colors.white.withAlpha(36)),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _selectionMode
                              ? shareAccent.withAlpha(170)
                              : Colors.white.withAlpha(30),
                        ),
                      ),
                      child: Icon(
                        _selectionMode
                            ? Icons.close_rounded
                            : Icons.ios_share_rounded,
                        size: 17,
                        color: _selectionMode ? shareAccent : iconInk,
                      ),
                    ),
                  ),
                ),
              if (_selectionMode)
                Positioned(
                  left: widget.compact ? 8 : 20,
                  right: widget.compact ? 12 : 20,
                  bottom: 12,
                  child: _MixifyLyricsShareSelectionBar(
                    selectedCount: _selectedIndices.length,
                    maxCount: LyricSelectionHelper.maxLines,
                    accentColor: shareAccent,
                    onCancel: _exitSelectionMode,
                    onCreateCard: () => _openShareCardSheet(
                      hasSynced: hasSynced,
                      syncedLines: hasSynced
                          ? lyricsDoc.syncedLines
                          : const <LyricLine>[],
                      plainRows: plainRows,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    }

    final progressListenable = widget.morphProgress;
    if (widget.adaptiveThemeEnabled && progressListenable != null) {
      return ListenableBuilder(
        listenable: progressListenable,
        builder: (_, __) => buildStage(progressListenable.value),
      );
    }
    return buildStage(1.0);
  }

  Widget _buildPlainLyrics(
    List<String> rows, {
    required List<int> validIndices,
    required Color lyricInk,
    required Color accentColor,
  }) {
    final bottomPad = _selectionMode ? 112.0 : (widget.compact ? 48.0 : 60.0);
    return ListView.separated(
      controller: _scrollCtrl,
      physics: const BouncingScrollPhysics(),
      addAutomaticKeepAlives: false,
      padding: widget.compact
          ? EdgeInsets.fromLTRB(8, 22, 16, bottomPad)
          : EdgeInsets.fromLTRB(24, 34, 24, bottomPad),
      itemCount: rows.length,
      separatorBuilder: (_, __) => SizedBox(height: widget.compact ? 10 : 14),
      itemBuilder: (context, i) {
        final isSelected = _selectionMode && _selectedIndices.contains(i);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _selectionMode
              ? () => _toggleSelectedLine(index: i, validIndices: validIndices)
              : null,
          onLongPress: !_selectionMode
              ? () => _enterSelectionMode(
                    validIndices: validIndices,
                    hasSynced: false,
                    anchorIndex: i,
                  )
              : null,
          child: AnimatedContainer(
            duration: _reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 180),
            padding: _selectionMode
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                : EdgeInsets.zero,
            decoration: isSelected
                ? BoxDecoration(
                    color: accentColor.withAlpha(42),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accentColor.withAlpha(160)),
                  )
                : null,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    rows[i],
                    style: context.text.headlineSmall?.copyWith(
                      fontSize: widget.compact ? 18.5 : 22.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.45,
                      height: 1.26,
                      color: _selectionMode
                          ? lyricInk.withAlpha(isSelected ? 255 : 138)
                          : lyricInk.withAlpha(232),
                    ),
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 10),
                  Icon(
                    Icons.check_circle_rounded,
                    size: 19,
                    color: accentColor,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSyncedScroller({
    required List<LyricLine> lines,
    required List<int> validIndices,
    required bool reduceMotion,
    required Color lyricInk,
    required Color accentColor,
  }) {
    final bottomPad = _selectionMode ? 124.0 : (widget.compact ? 68.0 : 96.0);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollStartNotification && n.dragDetails != null) {
          _onUserScrollStart();
        } else if (n is ScrollEndNotification && _userScrollingNotifier.value) {
          _onUserScrollEnd();
        }
        return false;
      },
      child: ListView.builder(
        key: const Key('mixify_synced_lyrics_list'),
        controller: _scrollCtrl,
        physics: const BouncingScrollPhysics(),
        scrollCacheExtent: const ScrollCacheExtent.pixels(192),
        addAutomaticKeepAlives: false,
        addRepaintBoundaries: true,
        padding: widget.compact
            ? EdgeInsets.fromLTRB(8, 20, 16, bottomPad)
            : EdgeInsets.fromLTRB(24, 34, 24, bottomPad),
        itemCount: lines.length,
        itemBuilder: (context, index) {
          final line = lines[index];
          final text = line.text.trim();
          if (text.isEmpty && !line.isInstrumental) {
            return const SizedBox.shrink();
          }
          final key = _lineKeys.putIfAbsent(index, GlobalKey.new);
          final startMs = line.timestamp.inMilliseconds;
          final endMs = line.endTime?.inMilliseconds ??
              (index + 1 < lines.length
                  ? lines[index + 1].timestamp.inMilliseconds
                  : startMs + 3500);
          final selectable = !line.isInstrumental && text.isNotEmpty;
          final isSelected =
              _selectionMode && _selectedIndices.contains(index);
          return _MixifyLyricLineTile(
            key: key,
            index: index,
            displayText: line.isInstrumental ? '• • •' : text,
            startMs: startMs,
            endMs: endMs,
            compact: widget.compact,
            lyricInk: lyricInk,
            accentColor: accentColor,
            selectionMode: _selectionMode,
            isSelected: isSelected,
            activeIndexListenable: _clock.lineIndex,
            clockMsListenable: _clock,
            userScrollingListenable: _userScrollingNotifier,
            reduceMotion: reduceMotion,
            onTap: () {
              if (_selectionMode) {
                if (selectable) {
                  _toggleSelectedLine(
                    index: index,
                    validIndices: validIndices,
                  );
                }
                return;
              }
              HapticFeedback.selectionClick();
              _userScrollingNotifier.value = false;
              _resumeAutoScrollTimer?.cancel();
              _resumeAutoScrollTimer = null;
              _lastScrolledIdx = -2;
              widget.onSeek(line.timestamp);
            },
            onLongPress: !_selectionMode && selectable
                ? () => _enterSelectionMode(
                      validIndices: validIndices,
                      hasSynced: true,
                      anchorIndex: index,
                    )
                : null,
          );
        },
      ),
    );
  }
}

/// Individual synced lyric row that ONLY rebuilds when its own visual bucket
/// (`isActive`, `isPast`, blur distance, or `userScrolling`)
/// changes — never on per-frame wipe ticks of another line.
class _MixifyLyricLineTile extends StatefulWidget {
  const _MixifyLyricLineTile({
    required this.index,
    required this.displayText,
    required this.startMs,
    required this.endMs,
    required this.activeIndexListenable,
    required this.clockMsListenable,
    required this.userScrollingListenable,
    required this.reduceMotion,
    required this.onTap,
    this.onLongPress,
    this.lyricInk = Colors.white,
    this.accentColor = Colors.white,
    this.selectionMode = false,
    this.isSelected = false,
    this.compact = false,
    super.key,
  });

  final int index;
  final String displayText;
  final int startMs;
  final int endMs;
  final ValueListenable<int> activeIndexListenable;
  final ValueListenable<double> clockMsListenable;
  final ValueListenable<bool> userScrollingListenable;
  final bool reduceMotion;
  final Color lyricInk;
  final Color accentColor;
  final bool selectionMode;
  final bool isSelected;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<_MixifyLyricLineTile> createState() => _MixifyLyricLineTileState();
}

class _MixifyLyricLineTileState extends State<_MixifyLyricLineTile> {
  late bool _isActive;
  late bool _isPast;
  late int _distBucket; // 0 = active, 1 = adjacent or before playback
  late bool _userScrolling;

  ({bool isActive, bool isPast, int distBucket, bool userScrolling})
      _computeState() {
    final activeIdx = widget.activeIndexListenable.value;
    final isActive = widget.index == activeIdx;
    final isPast = activeIdx >= 0 && widget.index < activeIdx;
    final rawDist = activeIdx < 0 ? 1 : (widget.index - activeIdx).abs();
    final distBucket = math.min(rawDist, _inactiveBlurs.length);
    return (
      isActive: isActive,
      isPast: isPast,
      distBucket: distBucket,
      userScrolling: widget.userScrollingListenable.value,
    );
  }

  void _syncState({bool notify = true}) {
    final next = _computeState();
    if (!notify) {
      _isActive = next.isActive;
      _isPast = next.isPast;
      _distBucket = next.distBucket;
      _userScrolling = next.userScrolling;
      return;
    }
    if (next.isActive == _isActive &&
        next.isPast == _isPast &&
        next.distBucket == _distBucket &&
        next.userScrolling == _userScrolling) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _isActive = next.isActive;
      _isPast = next.isPast;
      _distBucket = next.distBucket;
      _userScrolling = next.userScrolling;
    });
  }

  @override
  void initState() {
    super.initState();
    _syncState(notify: false);
    widget.activeIndexListenable.addListener(_onDependencyChanged);
    widget.userScrollingListenable.addListener(_onDependencyChanged);
  }

  @override
  void didUpdateWidget(covariant _MixifyLyricLineTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndexListenable != widget.activeIndexListenable) {
      oldWidget.activeIndexListenable.removeListener(_onDependencyChanged);
      widget.activeIndexListenable.addListener(_onDependencyChanged);
    }
    if (oldWidget.userScrollingListenable != widget.userScrollingListenable) {
      oldWidget.userScrollingListenable.removeListener(_onDependencyChanged);
      widget.userScrollingListenable.addListener(_onDependencyChanged);
    }
    _syncState(notify: false);
  }

  @override
  void dispose() {
    widget.activeIndexListenable.removeListener(_onDependencyChanged);
    widget.userScrollingListenable.removeListener(_onDependencyChanged);
    super.dispose();
  }

  void _onDependencyChanged() => _syncState(notify: true);

  @override
  Widget build(BuildContext context) {
    final selecting = widget.selectionMode;
    final selected = widget.isSelected;
    final baseStyle = context.text.headlineSmall?.copyWith(
      fontSize: widget.compact
          ? (_isActive && !selecting ? 21.5 : 18.5)
          : (_isActive && !selecting ? 26.5 : 23.0),
      fontWeight: FontWeight.w800,
      letterSpacing: -0.6,
      height: widget.compact ? 1.2 : 1.24,
      color: selecting
          ? widget.lyricInk.withAlpha(selected ? 255 : 138)
          : _isActive
              ? widget.lyricInk
              : widget.lyricInk.withAlpha(
                  _isPast ? 96 : _inactiveBlurs[_distBucket - 1].alpha,
                ),
    );

    final Widget content;
    if (_isActive && !selecting) {
      content = RepaintBoundary(
        child: _SequentialMultiLineWipeText(
          text: widget.displayText,
          style: baseStyle,
          startMs: widget.startMs,
          endMs: widget.endMs,
          clockMsListenable: widget.clockMsListenable,
        ),
      );
    } else if (selecting) {
      content = AnimatedContainer(
        duration: widget.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: selected
            ? BoxDecoration(
                color: widget.accentColor.withAlpha(42),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: widget.accentColor.withAlpha(160)),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: Text(widget.displayText, style: baseStyle)),
            if (selected) ...[
              const SizedBox(width: 10),
              Icon(
                Icons.check_circle_rounded,
                size: 19,
                color: widget.accentColor,
              ),
            ],
          ],
        ),
      );
    } else {
      // Give the filter loose constraints while keeping the full row tappable.
      content = Align(
        alignment: AlignmentDirectional.centerStart,
        child: RepaintBoundary(
          child: ImageFiltered(
            enabled: !widget.reduceMotion && !_userScrolling,
            imageFilter: _inactiveBlurs[_distBucket - 1].filter,
            child: Text(widget.displayText, style: baseStyle),
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: selecting
              ? (widget.compact ? 4 : 5)
              : (widget.compact
                  ? (_isActive ? 8 : 6)
                  : (_isActive ? 12 : 9)),
        ),
        child: AnimatedScale(
          duration: widget.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.centerLeft,
          scale: (_isActive || selecting) ? 1.0 : 0.96,
          child: content,
        ),
      ),
    );
  }
}

class _MixifyLyricsShareSelectionBar extends StatelessWidget {
  const _MixifyLyricsShareSelectionBar({
    required this.selectedCount,
    required this.maxCount,
    required this.accentColor,
    required this.onCancel,
    required this.onCreateCard,
  });

  final int selectedCount;
  final int maxCount;
  final Color accentColor;
  final VoidCallback onCancel;
  final VoidCallback onCreateCard;

  @override
  Widget build(BuildContext context) {
    final ctaFg = accentColor.computeLuminance() > 0.36
        ? const Color(0xFF101216)
        : Colors.white;
    return Container(
      key: const Key('mixify_lyrics_share_selection_bar'),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xEE14161F),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withAlpha(110)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(128),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            key: const Key('mixify_lyrics_cancel_selection_button'),
            behavior: HitTestBehavior.opaque,
            onTap: onCancel,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 18,
                color: Colors.white.withAlpha(186),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$selectedCount/$maxCount selected',
                  style: context.text.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  selectedCount < maxCount
                      ? 'Tap adjacent lines to add'
                      : 'Max $maxCount lines selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontSize: 11,
                    color: Colors.white.withAlpha(176),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            key: const Key('mixify_lyrics_create_card_cta'),
            onTap: selectedCount > 0 ? onCreateCard : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: ctaFg,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Create Card',
                    style: context.text.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: ctaFg,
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

class _CachedVisualLine {
  const _CachedVisualLine({
    required this.text,
    required this.width,
    required this.height,
    required this.startFrac,
    required this.spanFrac,
  });

  final String text;
  final double width;
  final double height;
  final double startFrac;
  final double spanFrac;
}

/// Renders an active lyric line whose horizontal karaoke wipe progresses
/// strictly one visual wrapped line at a time (top line completes before the
/// second wrapped line begins wiping).
///
/// Caches `TextPainter` wrapped-line splits across frames and paints the exact
/// left-to-right gradient wipe via `TextStyle.foreground` (zero per-frame
/// `TextPainter` layout and zero nested `ShaderMask` GPU `saveLayer`).
class _SequentialMultiLineWipeText extends StatefulWidget {
  const _SequentialMultiLineWipeText({
    required this.text,
    required this.style,
    required this.startMs,
    required this.endMs,
    required this.clockMsListenable,
  });

  final String text;
  final TextStyle? style;
  final int startMs;
  final int endMs;
  final ValueListenable<double> clockMsListenable;

  @override
  State<_SequentialMultiLineWipeText> createState() =>
      _SequentialMultiLineWipeTextState();
}

class _SequentialMultiLineWipeTextState
    extends State<_SequentialMultiLineWipeText> {
  String? _cachedText;
  TextStyle? _cachedStyle;
  double? _cachedMaxW;
  TextScaler? _cachedScaler;
  TextDirection? _cachedDir;
  List<_CachedVisualLine> _cachedLines = const <_CachedVisualLine>[];
  TextStyle? _cachedColorlessStyle;

  @visibleForTesting
  int debugLayoutCount = 0;

  static TextStyle _stripColor(TextStyle s) {
    return TextStyle(
      inherit: s.inherit,
      fontSize: s.fontSize,
      fontWeight: s.fontWeight,
      fontStyle: s.fontStyle,
      letterSpacing: s.letterSpacing,
      wordSpacing: s.wordSpacing,
      textBaseline: s.textBaseline,
      height: s.height,
      leadingDistribution: s.leadingDistribution,
      locale: s.locale,
      shadows: s.shadows,
      fontFeatures: s.fontFeatures,
      fontVariations: s.fontVariations,
      decoration: s.decoration,
      decorationColor: s.decorationColor,
      decorationStyle: s.decorationStyle,
      decorationThickness: s.decorationThickness,
      fontFamily: s.fontFamily,
      fontFamilyFallback: s.fontFamilyFallback,
    );
  }

  List<_CachedVisualLine> _resolveVisualLines({
    required String text,
    required TextStyle effectiveStyle,
    required double maxW,
    required TextScaler textScaler,
    required TextDirection dir,
  }) {
    if (_cachedText == text &&
        _cachedStyle == effectiveStyle &&
        _cachedMaxW == maxW &&
        _cachedScaler == textScaler &&
        _cachedDir == dir &&
        _cachedLines.isNotEmpty) {
      return _cachedLines;
    }

    debugLayoutCount++;
    _cachedText = text;
    _cachedStyle = effectiveStyle;
    _cachedMaxW = maxW;
    _cachedScaler = textScaler;
    _cachedDir = dir;
    _cachedColorlessStyle = _stripColor(effectiveStyle);

    final tp = TextPainter(
      text: TextSpan(text: text, style: effectiveStyle),
      textDirection: dir,
      textScaler: textScaler,
    )..layout(maxWidth: maxW);

    final metrics = tp.computeLineMetrics();
    if (metrics.length <= 1) {
      final w = metrics.isNotEmpty
          ? math.max(1.0, metrics.first.width)
          : math.max(1.0, tp.width);
      final h = metrics.isNotEmpty
          ? math.max(1.0, metrics.first.height)
          : math.max(1.0, tp.height);
      tp.dispose();
      _cachedLines = <_CachedVisualLine>[
        _CachedVisualLine(
          text: text,
          width: w,
          height: h,
          startFrac: 0.0,
          spanFrac: 1.0,
        ),
      ];
      return _cachedLines;
    }

    final rawLines = <({String text, double width, double height})>[];
    var cursor = 0;
    for (final m in metrics) {
      if (cursor >= text.length) break;
      final range = tp.getLineBoundary(TextPosition(offset: cursor));
      var end = range.end.clamp(cursor, text.length);
      if (end <= cursor) {
        end = tp
            .getPositionForOffset(
              Offset(m.width, m.baseline - m.ascent * 0.5),
            )
            .offset
            .clamp(cursor + 1, text.length);
      }
      final chunk = text.substring(cursor, end).trimRight();
      if (chunk.isNotEmpty) {
        double chunkWidth = math.max(1.0, m.width);
        if (chunk.length != end - cursor) {
          final singleTp = TextPainter(
            text: TextSpan(text: chunk, style: effectiveStyle),
            textDirection: dir,
            textScaler: textScaler,
            maxLines: 1,
          )..layout();
          chunkWidth = math.max(1.0, singleTp.width);
          singleTp.dispose();
        }
        rawLines.add(
          (
            text: chunk,
            width: chunkWidth,
            height: math.max(1.0, m.height),
          ),
        );
      }
      cursor = end;
      while (cursor < text.length && text[cursor] == ' ') {
        cursor++;
      }
    }
    tp.dispose();

    if (rawLines.length <= 1) {
      final single = rawLines.isNotEmpty
          ? rawLines.first
          : (text: text, width: 1.0, height: 1.0);
      _cachedLines = <_CachedVisualLine>[
        _CachedVisualLine(
          text: single.text,
          width: single.width,
          height: single.height,
          startFrac: 0.0,
          spanFrac: 1.0,
        ),
      ];
      return _cachedLines;
    }

    final totalWidth = rawLines.fold<double>(0.0, (sum, l) => sum + l.width);
    var acc = 0.0;
    final built = <_CachedVisualLine>[];
    for (final line in rawLines) {
      final startFrac = acc / totalWidth;
      final spanFrac = math.max(0.001, line.width / totalWidth);
      acc += line.width;
      built.add(
        _CachedVisualLine(
          text: line.text,
          width: line.width,
          height: line.height,
          startFrac: startFrac,
          spanFrac: spanFrac,
        ),
      );
    }
    _cachedLines = List<_CachedVisualLine>.unmodifiable(built);
    return _cachedLines;
  }

  @override
  void didUpdateWidget(covariant _SequentialMultiLineWipeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.style != widget.style) {
      _cachedText = null;
      _cachedLines = const <_CachedVisualLine>[];
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = widget.style ?? DefaultTextStyle.of(context).style;
    final textScaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    final spanMs = math.max(300, widget.endMs - widget.startMs);

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : double.infinity;

        final visualLines = _resolveVisualLines(
          text: widget.text,
          effectiveStyle: effectiveStyle,
          maxW: maxW,
          textScaler: textScaler,
          dir: dir,
        );
        final colorlessStyle =
            _cachedColorlessStyle ?? _stripColor(effectiveStyle);

        return ValueListenableBuilder<double>(
          valueListenable: widget.clockMsListenable,
          builder: (context, posMs, _) {
            final progress =
                ((posMs - widget.startMs) / spanMs).clamp(0.0, 1.0);
            if (visualLines.length == 1) {
              return _buildWipedLine(
                visualLines.first,
                effectiveStyle,
                colorlessStyle,
                progress,
                dir,
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in visualLines)
                  _buildWipedLine(
                    line,
                    effectiveStyle,
                    colorlessStyle,
                    ((progress - line.startFrac) / line.spanFrac)
                        .clamp(0.0, 1.0),
                    dir,
                  ),
              ],
            );
            },
          );
        },
      ),
    );
  }

  Widget _buildWipedLine(
    _CachedVisualLine line,
    TextStyle baseStyle,
    TextStyle colorlessStyle,
    double p,
    TextDirection dir,
  ) {
    final ink = baseStyle.color ?? Colors.white;
    if (p <= 0.001) {
      return Text(
        line.text,
        maxLines: 1,
        softWrap: false,
        style: baseStyle.copyWith(color: ink.withAlpha(156)),
      );
    }
    if (p >= 0.999) {
      return Text(
        line.text,
        maxLines: 1,
        softWrap: false,
        style: baseStyle.copyWith(color: ink),
      );
    }
    final edge = (p * 1.04).clamp(0.0, 1.0);
    final soft = (edge + 0.16).clamp(0.0, 1.0);
    final isRtl = dir == TextDirection.rtl;
    final shaderRect = Rect.fromLTWH(0.0, 0.0, line.width, line.height);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: isRtl ? Alignment.centerRight : Alignment.centerLeft,
        end: isRtl ? Alignment.centerLeft : Alignment.centerRight,
        colors: [
          ink,
          ink.withAlpha(246),
          ink.withAlpha(156),
        ],
        stops: [0.0, edge, soft],
      ).createShader(shaderRect);

    return Text(
      line.text,
      maxLines: 1,
      softWrap: false,
      style: colorlessStyle.copyWith(foreground: paint),
    );
  }
}
