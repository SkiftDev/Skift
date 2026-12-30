import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/lyrics_document.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import 'lyric_share_card_sheet.dart';
import 'lyric_tools_page.dart';

/// Full-featured synced & plain lyrics stage ported from Skift Web
/// (`assets/js/lyrics-engine.js`) and tuned for 60/120fps mobile rendering:
/// - Zero-rebuild position tracking via [ValueListenable] (inactive rows never
///   rebuild on audio ticks; only the 2 transitioning rows update on line change)
/// - GPU-composited scale transitions (zero `fontSize` relayout thrash)
/// - Measured-height auto-scroll that smoothly tracks adjacent lines AND jumps
///   accurately to off-screen lines on initial open or far seeks
/// - Scoped word-by-word karaoke highlighting (rebuilds only on word boundary)
/// - Memoized romanization and non-Latin script detection per loaded document
/// - Tap-to-seek, Synced/Plain toggle, Romanization (`Aa`), Sync Offset dock,
///   Alternate LRC cut switcher, and zero-flash L1 cache hydration
class LyricsStage extends ConsumerStatefulWidget {
  const LyricsStage({
    required this.track,
    required this.position,
    required this.onSeek,
    super.key,
    this.positionListenable,
    this.accentColor,
  });

  final MediaTrack track;
  final Duration position;
  final ValueListenable<Duration>? positionListenable;
  final ValueChanged<Duration> onSeek;
  final Color? accentColor;

  @override
  ConsumerState<LyricsStage> createState() => _LyricsStageState();
}

/// Precomputed per-document/variant metadata so `build()` never rescans lines
/// or runs regexes on playback ticks.
class _PreparedLyrics {
  _PreparedLyrics({
    required this.doc,
    required this.variantIdx,
    required this.activeLines,
    required this.hasSynced,
    required this.hasWordSync,
    required this.hasNonLatin,
    required this.syncedBadge,
    required this.plainBadge,
    required this.plainLines,
  });

  final LyricsDocument doc;
  final int variantIdx;
  final List<LyricLine> activeLines;
  final bool hasSynced;
  final bool hasWordSync;
  final bool hasNonLatin;
  final String syncedBadge;
  final String plainBadge;
  final List<String> plainLines;

  final Map<int, String> _romanSyncedCache = {};
  final Map<int, String> _romanPlainCache = {};

  String romanizedSyncedAt(int index) {
    return _romanSyncedCache.putIfAbsent(index, () {
      final line = activeLines[index];
      if (line.romanized.isNotEmpty) return line.romanized;
      return LyricsDocument.romanizeText(line.text);
    });
  }

  String romanizedPlainAt(int index) {
    return _romanPlainCache.putIfAbsent(
      index,
      () => LyricsDocument.romanizeText(plainLines[index]),
    );
  }

  static _PreparedLyrics build(LyricsDocument doc, int variantIdx) {
    final totalVariants = 1 + doc.alternates.length;
    final safeVariant = variantIdx.clamp(0, totalVariants - 1);
    final activeLines = safeVariant == 0
        ? doc.syncedLines
        : doc.alternates[safeVariant - 1].syncedLines;

    var hasSynced = false;
    var hasWordSync = false;
    var hasNonLatin = false;
    for (final line in activeLines) {
      if (!hasSynced && !line.isInstrumental && line.text.trim().isNotEmpty) {
        hasSynced = true;
      }
      if (!hasWordSync && line.hasWords) {
        hasWordSync = true;
      }
      if (!hasNonLatin &&
          (line.romanized.isNotEmpty ||
              LyricsDocument.hasNonLatinScript(line.text))) {
        hasNonLatin = true;
      }
    }
    if (!hasNonLatin) {
      hasNonLatin = LyricsDocument.hasNonLatinScript(doc.plainLyrics);
    }

    final syncedBadge = hasWordSync ? 'WORD-SYNC' : 'SYNCED';
    const plainBadge = 'PLAIN LYRICS';

    return _PreparedLyrics(
      doc: doc,
      variantIdx: safeVariant,
      activeLines: activeLines,
      hasSynced: hasSynced,
      hasWordSync: hasWordSync,
      hasNonLatin: hasNonLatin,
      syncedBadge: syncedBadge,
      plainBadge: plainBadge,
      plainLines: doc.plainLyrics.split('\n'),
    );
  }
}

class _LyricsStageState extends ConsumerState<LyricsStage> {
  static const double _listTopPadding = 12.0;
  static const double _rowSeparatorHeight = 22.0;
  static const double _fallbackRowHeight = 52.0;

  final ScrollController _scrollController = ScrollController();
  late final ValueNotifier<Duration> _fallbackPosNotifier;
  final _ObservableNotifier<int> _activeIdxNotifier =
      _ObservableNotifier<int>(-1);
  final ValueNotifier<bool> _userScrolledAwayNotifier =
      ValueNotifier<bool>(false);
  final _rows = <int, RenderBox>{};
  bool _dragging = false;
  bool _reduceMotion = false;
  final Map<int, double> _itemHeights = {};

  ValueListenable<Duration>? _boundPosListenable;
  _PreparedLyrics? _prepared;
  List<LyricLine> _syncedLines = const [];
  int _savedOffsetMs = 0;
  bool _effectivePlainMode = false;

  bool _showPlainMode = false;
  bool _showOffsetDock = false;
  bool _selectionMode = false;
  List<int> _selectedIndices = const <int>[];
  int _selectedVariantIdx = 0;
  DateTime _userScrollPauseUntil = DateTime.fromMillisecondsSinceEpoch(0);
  bool _hasPerformedInitialScroll = false;
  bool _scrollScheduled = false;
  int _pendingScrollTarget = -1;
  bool _pendingScrollImmediate = false;

  ValueListenable<Duration> get _posSource =>
      widget.positionListenable ?? _fallbackPosNotifier;

  @override
  void initState() {
    super.initState();
    _fallbackPosNotifier = ValueNotifier<Duration>(widget.position);
    _attachPositionListener();
  }

  @override
  void didUpdateWidget(covariant LyricsStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.positionListenable == null &&
        oldWidget.position != widget.position) {
      _fallbackPosNotifier.value = widget.position;
    }
    if (oldWidget.positionListenable != widget.positionListenable) {
      _attachPositionListener();
    }
    if (oldWidget.track.id != widget.track.id) {
      _showPlainMode = false;
      _selectionMode = false;
      _selectedIndices = const <int>[];
      _selectedVariantIdx = 0;
      _prepared = null;
      _syncedLines = const [];
      _itemHeights.clear();
      _hasPerformedInitialScroll = false;
      _userScrollPauseUntil = DateTime.fromMillisecondsSinceEpoch(0);
      _userScrolledAwayNotifier.value = false;
      _activeIdxNotifier.value = -1;
    }
  }

  @override
  void dispose() {
    _boundPosListenable?.removeListener(_onPositionTick);
    _scrollController.dispose();
    _fallbackPosNotifier.dispose();
    _activeIdxNotifier.dispose();
    _userScrolledAwayNotifier.dispose();
    super.dispose();
  }

  void _attachPositionListener() {
    final next = _posSource;
    if (identical(_boundPosListenable, next)) return;
    _boundPosListenable?.removeListener(_onPositionTick);
    _boundPosListenable = next;
    _boundPosListenable!.addListener(_onPositionTick);
  }

  void _onPositionTick() {
    if (_effectivePlainMode || _selectionMode || _syncedLines.isEmpty) return;
    final effectiveMs = _posSource.value.inMilliseconds - _savedOffsetMs + 30;
    final nextIdx =
        LyricsDocument.activeIndexForLines(_syncedLines, effectiveMs);
    if (nextIdx != _activeIdxNotifier.value) {
      _activeIdxNotifier.value = nextIdx;
      _scheduleAutoScroll(nextIdx, immediate: !_hasPerformedInitialScroll);
    }
  }

  double _averageMeasuredRowHeight() {
    if (_itemHeights.isEmpty) return _fallbackRowHeight;
    var sum = 0.0;
    for (final h in _itemHeights.values) {
      sum += h;
    }
    return (sum / _itemHeights.length).clamp(28.0, 140.0);
  }

  double _targetScrollOffsetFor(int index) {
    final pos = _scrollController.position;
    final row = _rows[index];
    // Visible and cached rows already have an exact offset in the sliver.
    if (row != null && row.attached && row.hasSize) {
      final top =
          RenderAbstractViewport.of(row).getOffsetToReveal(row, 0).offset;
      return (top + row.size.height / 2 - pos.viewportDimension * .34)
          .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    }
    final avgH = _averageMeasuredRowHeight();
    var y = _listTopPadding;
    for (var i = 0; i < index; i++) {
      y += (_itemHeights[i] ?? avgH) + _rowSeparatorHeight;
    }
    final rowH = _itemHeights[index] ?? avgH;
    final target = y - (pos.viewportDimension * 0.34) + (rowH * 0.5);
    return target.clamp(pos.minScrollExtent, pos.maxScrollExtent);
  }

  void _scrollToLine(int index, {bool immediate = false}) {
    if (index < 0 || !_scrollController.hasClients) return;
    final target = _targetScrollOffsetFor(index);
    final current = _scrollController.offset;
    if ((target - current).abs() < 1.5) return;

    if (immediate ||
        _reduceMotion ||
        (target - current).abs() >
            _scrollController.position.viewportDimension * 1.5) {
      _scrollController.jumpTo(target);
      // Refine once after items around `index` finish measuring their exact heights.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        if (_activeIdxNotifier.value != index ||
            _selectionMode ||
            _dragging ||
            _userScrolledAwayNotifier.value ||
            _effectivePlainMode) {
          return;
        }
        final refined = _targetScrollOffsetFor(index);
        if ((refined - _scrollController.offset).abs() > 14.0) {
          if (_reduceMotion) {
            _scrollController.jumpTo(refined);
            return;
          }
          _scrollController.animateTo(
            refined,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      });
    } else {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _scheduleAutoScroll(int activeIdx, {bool immediate = false}) {
    if (activeIdx < 0 || _selectionMode || _dragging) return;
    final now = DateTime.now();
    if (!immediate && now.isBefore(_userScrollPauseUntil)) return;

    _pendingScrollTarget = activeIdx;
    _pendingScrollImmediate = _pendingScrollImmediate || immediate;
    if (_scrollScheduled) return;
    _scrollScheduled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      final idx = _pendingScrollTarget;
      final imm = _pendingScrollImmediate;
      _pendingScrollTarget = -1;
      _pendingScrollImmediate = false;
      if (!mounted ||
          idx < 0 ||
          _effectivePlainMode ||
          _selectionMode ||
          _dragging ||
          idx != _activeIdxNotifier.value) {
        return;
      }
      if (!imm && DateTime.now().isBefore(_userScrollPauseUntil)) return;
      _hasPerformedInitialScroll = true;
      _scrollToLine(idx, immediate: imm);
      if (_userScrolledAwayNotifier.value) {
        _userScrolledAwayNotifier.value = false;
      }
    });
    // Far seeks can change the index without changing any mounted row.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _handleUserScroll(UserScrollNotification notification) {
    _dragging = notification.direction != ScrollDirection.idle;
    _userScrollPauseUntil = DateTime.now().add(const Duration(seconds: 4));
    if (_dragging) {
      if (!_userScrolledAwayNotifier.value) {
        _userScrolledAwayNotifier.value = true;
      }
    }
  }

  int? _currentLiveDurationSec() {
    final playback = ref.read(audioControllerProvider);
    if (playback.currentTrack?.id == widget.track.id &&
        playback.duration.inSeconds > 10) {
      return playback.duration.inSeconds;
    }
    return null;
  }

  void _refreshLyrics() {
    HapticFeedback.selectionClick();
    setState(() {
      _showPlainMode = false;
      _selectionMode = false;
      _selectedIndices = const <int>[];
      _selectedVariantIdx = 0;
      _prepared = null;
      _itemHeights.clear();
      _hasPerformedInitialScroll = false;
    });
    ref.read(directLyricsClientProvider).evictTrack(
          widget.track,
          durationOverrideSec: _currentLiveDurationSec(),
        );
    ref.invalidate(activeTrackLyricsProvider(widget.track));
  }

  List<int> _validSelectableIndices(
    _PreparedLyrics prepared,
    bool effectivePlainMode,
  ) {
    if (effectivePlainMode) {
      return <int>[
        for (var i = 0; i < prepared.plainLines.length; i++)
          if (prepared.plainLines[i].trim().isNotEmpty) i,
      ];
    }
    return <int>[
      for (var i = 0; i < prepared.activeLines.length; i++)
        if (!prepared.activeLines[i].isInstrumental &&
            prepared.activeLines[i].text.trim().isNotEmpty)
          i,
    ];
  }

  void _enterSelectionMode({
    required _PreparedLyrics prepared,
    required bool effectivePlainMode,
    int? anchorIndex,
  }) {
    final valid = _validSelectableIndices(prepared, effectivePlainMode);
    if (valid.isEmpty) return;

    int initial = anchorIndex ?? -1;
    if (!valid.contains(initial)) {
      if (!effectivePlainMode && valid.contains(_activeIdxNotifier.value)) {
        initial = _activeIdxNotifier.value;
      } else {
        initial = valid.first;
      }
    }
    HapticFeedback.mediumImpact();
    if (!effectivePlainMode &&
        _scrollController.hasClients &&
        _scrollController.position.isScrollingNotifier.value) {
      _scrollController.jumpTo(_scrollController.offset);
    }
    setState(() {
      _selectionMode = true;
      _showOffsetDock = false;
      _selectedIndices = <int>[initial];
    });
  }

  void _toggleSelectedLine({
    required _PreparedLyrics prepared,
    required bool effectivePlainMode,
    required int index,
  }) {
    final valid = _validSelectableIndices(prepared, effectivePlainMode);
    final next = LyricSelectionHelper.toggleIndex(
      current: _selectedIndices,
      tappedIndex: index,
      validIndices: valid,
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
    });
  }

  Future<void> _openShareCardSheet(
    _PreparedLyrics prepared,
    bool effectivePlainMode,
  ) async {
    final texts = <String>[
      for (final idx in _selectedIndices)
        if (effectivePlainMode)
          if (idx >= 0 && idx < prepared.plainLines.length)
            prepared.plainLines[idx].trim()
          else
            ''
        else if (idx >= 0 && idx < prepared.activeLines.length)
          prepared.activeLines[idx].text.trim(),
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
      });
    }
  }

  String _formatOffsetLabel(int offsetMs) {
    final sec = offsetMs / 1000.0;
    final sign = offsetMs > 0 ? '+' : '';
    return '$sign${sec.toStringAsFixed(1)}s';
  }

  _PreparedLyrics _resolvePrepared(LyricsDocument doc) {
    final totalVariants = 1 + doc.alternates.length;
    final safeVariant = _selectedVariantIdx.clamp(0, totalVariants - 1);
    final cached = _prepared;
    if (cached != null &&
        identical(cached.doc, doc) &&
        cached.variantIdx == safeVariant) {
      return cached;
    }
    final built = _PreparedLyrics.build(doc, safeVariant);
    _prepared = built;
    _itemHeights.clear();
    _hasPerformedInitialScroll = false;
    return built;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    final activeAccent = widget.accentColor ?? tokens.accent;
    if (widget.track.isLive) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TyfsIcon(
              TyfsIconGlyph.radioWave,
              size: 40,
              color: tokens.inkMuted,
            ),
            const SizedBox(height: 12),
            Text(
              'Live Radio Broadcast',
              style: context.text.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Synced lyrics are available for YouTube Music, SoundCloud, and Local Crate tracks.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
          ],
        ),
      );
    }

    final lyricsAsync = ref.watch(activeTrackLyricsProvider(widget.track));
    final romanizeEnabled = ref.watch(lyricsRomanizeProvider);
    final lyricsPrefs = ref.watch(
      appSettingsProvider.select(
        (s) => (
          fontScale: s.lyricsFontScale,
          alignment: s.lyricsAlignment,
        ),
      ),
    );
    final trackOffsetKey = widget.track.id;
    // Select only this track's offset so nudging another track never rebuilds here.
    final trackSavedOffset = ref.watch(
      lyricsOffsetMapProvider.select((m) => m[trackOffsetKey]),
    );

    // Zero-flash L1 cache peek while FutureProvider resolves on first frame.
    final resolvedDoc = lyricsAsync.whenOrNull(data: (doc) => doc) ??
        (lyricsAsync.isLoading
            ? ref.read(directLyricsClientProvider).peekCached(
                  widget.track,
                  durationOverrideSec: _currentLiveDurationSec(),
                )
            : null);

    final isLyricsLoading = resolvedDoc == null && !lyricsAsync.hasError;

    return SkiftSkeletonHandoff(
      isLoading: isLyricsLoading,
      skeleton: const _LyricsLoadingSkeleton(),
      child: resolvedDoc == null
          ? _LyricsEmptyState(
              title: 'Lyrics unavailable right now',
              subtitle: 'Check your internet connection and tap retry.',
              onRetry: _refreshLyrics,
            )
          : _buildLoadedStage(
              context: context,
              doc: resolvedDoc,
              tokens: tokens,
              activeAccent: activeAccent,
              romanizeEnabled: romanizeEnabled,
              lyricsFontScale: lyricsPrefs.fontScale,
              lyricsAlignment: lyricsPrefs.alignment,
              trackOffsetKey: trackOffsetKey,
              trackSavedOffset: trackSavedOffset,
            ),
    );
  }

  Widget _buildLoadedStage({
    required BuildContext context,
    required LyricsDocument doc,
    required SkiftThemeTokens tokens,
    required Color activeAccent,
    required bool romanizeEnabled,
    required double lyricsFontScale,
    required LyricsTextAlignment lyricsAlignment,
    required String trackOffsetKey,
    required int? trackSavedOffset,
  }) {
    if (!doc.found) {
      _syncedLines = const [];
      _effectivePlainMode = true;
      if (doc.instrumental) {
        return _LyricsEmptyState(
          title: 'Instrumental Track',
          subtitle: 'No sung lyrics detected for this track.',
          onRetry: _refreshLyrics,
        );
      }
      return _LyricsEmptyState(
        title: 'No lyrics found for this track',
        subtitle: 'No lyrics are available for this track right now.',
        onRetry: _refreshLyrics,
      );
    }

    final prepared = _resolvePrepared(doc);
    final totalVariants = 1 + doc.alternates.length;
    final safeVariant = prepared.variantIdx;
    final activeLines = prepared.activeLines;
    final hasSynced = prepared.hasSynced;
    final effectivePlainMode = _showPlainMode || !hasSynced;
    final savedOffsetMs = trackSavedOffset ?? doc.offsetMs;

    if (_effectivePlainMode != effectivePlainMode) _dragging = false;
    _syncedLines = activeLines;
    _savedOffsetMs = savedOffsetMs;
    _effectivePlainMode = effectivePlainMode;

    if (!effectivePlainMode && !_selectionMode) {
      final effectiveMs = _posSource.value.inMilliseconds - savedOffsetMs + 30;
      final currentActive =
          LyricsDocument.activeIndexForLines(activeLines, effectiveMs);
      if (currentActive != _activeIdxNotifier.value) {
        if (!_activeIdxNotifier.isObserved) {
          _activeIdxNotifier.value = currentActive;
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _effectivePlainMode) return;
            _onPositionTick();
          });
        }
      }
      if (!_hasPerformedInitialScroll && currentActive >= 0) {
        _scheduleAutoScroll(currentActive, immediate: true);
      }
    }

    return Column(
      key: const Key('lyrics_stage_loaded'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Icon(
                      effectivePlainMode
                          ? Icons.notes_rounded
                          : Icons.graphic_eq_rounded,
                      size: 18,
                      color:
                          effectivePlainMode ? tokens.inkMuted : activeAccent,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      effectivePlainMode
                          ? prepared.plainBadge
                          : prepared.syncedBadge,
                      style: context.text.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: .6,
                        fontSize: 10,
                        color:
                            effectivePlainMode ? tokens.inkMuted : activeAccent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (hasSynced) ...[
                      _MiniControlPill(
                        key: const Key('lyrics_mode_toggle'),
                        label: effectivePlainMode ? 'Synced' : 'Plain',
                        active: effectivePlainMode,
                        accentColor: activeAccent,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _showPlainMode = !_showPlainMode;
                            _selectionMode = false;
                            _selectedIndices = const <int>[];
                            if (!_showPlainMode) {
                              _hasPerformedInitialScroll = false;
                            }
                          });
                        },
                      ),
                      const SizedBox(width: 5),
                    ],
                    if (prepared.hasNonLatin) ...[
                      _MiniControlPill(
                        key: const Key('lyrics_romanize_toggle'),
                        label: 'Aa',
                        active: romanizeEnabled,
                        accentColor: activeAccent,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref.read(lyricsRomanizeProvider.notifier).toggle();
                        },
                      ),
                      const SizedBox(width: 5),
                    ],
                    if (!effectivePlainMode && doc.alternates.isNotEmpty) ...[
                      _MiniControlPill(
                        key: const Key('lyrics_alt_switcher'),
                        label: 'Cut ${safeVariant + 1}/$totalVariants',
                        active: safeVariant > 0,
                        accentColor: activeAccent,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedVariantIdx =
                                (safeVariant + 1) % totalVariants;
                            _selectionMode = false;
                            _selectedIndices = const <int>[];
                            _itemHeights.clear();
                            _hasPerformedInitialScroll = false;
                          });
                        },
                      ),
                      const SizedBox(width: 5),
                    ],
                    if (!effectivePlainMode) ...[
                      _MiniControlPill(
                        key: const Key('lyrics_offset_toggle'),
                        label: savedOffsetMs == 0
                            ? 'Sync'
                            : _formatOffsetLabel(savedOffsetMs),
                        active: _showOffsetDock || savedOffsetMs != 0,
                        accentColor: activeAccent,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _showOffsetDock = !_showOffsetDock);
                        },
                      ),
                      const SizedBox(width: 5),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              key: const Key('lyrics_tools'),
              tooltip: 'Lyric tools',
              icon: Icon(Icons.manage_search_rounded, color: tokens.ink),
              onPressed: () => LyricToolsPage.show(
                context,
                widget.track,
                document: doc,
                variant: safeVariant,
                offsetMs: savedOffsetMs,
              ),
            ),
            if (_validSelectableIndices(prepared, effectivePlainMode)
                .isNotEmpty) ...[
              IconButton(
                key: const Key('lyrics_share_card_button'),
                tooltip: _selectionMode ? 'Cancel selection' : 'Share lyrics',
                onPressed: () {
                  if (_selectionMode) {
                    _exitSelectionMode();
                  } else {
                    _enterSelectionMode(
                      prepared: prepared,
                      effectivePlainMode: effectivePlainMode,
                    );
                  }
                },
                icon: Icon(
                  _selectionMode
                      ? Icons.close_rounded
                      : Icons.ios_share_rounded,
                  size: 20,
                  color: _selectionMode ? activeAccent : tokens.ink,
                ),
              ),
            ],
            IconButton(
              key: const Key('lyrics_refresh_button'),
              tooltip: 'Refresh lyrics',
              onPressed: _refreshLyrics,
              icon:
                  Icon(Icons.refresh_rounded, size: 21, color: tokens.inkMuted),
            ),
          ],
        ),

        // 2. Collapsible Sync Offset Dock
        if (!effectivePlainMode && _showOffsetDock) ...[
          const SizedBox(height: 10),
          _LyricsOffsetDock(
            offsetMs: savedOffsetMs,
            offsetLabel: _formatOffsetLabel(savedOffsetMs),
            accentColor: activeAccent,
            onNudge: (deltaMs) {
              HapticFeedback.selectionClick();
              ref
                  .read(lyricsOffsetMapProvider.notifier)
                  .nudge(trackOffsetKey, deltaMs);
            },
            onReset: () {
              HapticFeedback.selectionClick();
              ref
                  .read(lyricsOffsetMapProvider.notifier)
                  .setOffset(trackOffsetKey, 0);
            },
          ),
        ],

        const SizedBox(height: 12),

        // 3. Main Lyric Stage (Synced Auto-Scrolling + Word Karaoke OR Plain Text)
        Expanded(
          child: Stack(
            children: [
              if (effectivePlainMode)
                _PlainLyricsView(
                  prepared: prepared,
                  romanize: romanizeEnabled,
                  fontScale: lyricsFontScale,
                  textAlignment: lyricsAlignment,
                  accentColor: activeAccent,
                  selectionMode: _selectionMode,
                  selectedIndices: _selectedIndices,
                  onTapLine: (index) {
                    if (_selectionMode) {
                      _toggleSelectedLine(
                        prepared: prepared,
                        effectivePlainMode: true,
                        index: index,
                      );
                    }
                  },
                  onLongPressLine: (index) {
                    _enterSelectionMode(
                      prepared: prepared,
                      effectivePlainMode: true,
                      anchorIndex: index,
                    );
                  },
                )
              else
                NotificationListener<UserScrollNotification>(
                  onNotification: (n) {
                    _handleUserScroll(n);
                    return false;
                  },
                  child: ListView.separated(
                    controller: _scrollController,
                    padding: EdgeInsets.only(
                      top: _listTopPadding,
                      bottom: _selectionMode ? 116 : 96,
                    ),
                    scrollCacheExtent: const ScrollCacheExtent.pixels(220),
                    physics: SkiftScrollPhysics.sheet,
                    itemCount: activeLines.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: _rowSeparatorHeight),
                    itemBuilder: (context, index) {
                      final line = activeLines[index];
                      final romanText = romanizeEnabled
                          ? prepared.romanizedSyncedAt(index)
                          : '';
                      final selectionRank =
                          _selectionMode ? _selectedIndices.indexOf(index) : -1;
                      final canSelect =
                          !line.isInstrumental && line.text.trim().isNotEmpty;

                      return _MeasureHeight(
                        index: index,
                        rows: _rows,
                        heights: _itemHeights,
                        child: _SyncedLyricRow(
                          index: index,
                          line: line,
                          romanizedText: romanText,
                          activeIdxListenable: _activeIdxNotifier,
                          positionListenable: _posSource,
                          savedOffsetMs: savedOffsetMs,
                          accentColor: activeAccent,
                          fontScale: lyricsFontScale,
                          textAlignment: lyricsAlignment,
                          selectionMode: _selectionMode,
                          selectionBadgeNumber:
                              selectionRank >= 0 ? selectionRank + 1 : null,
                          onLongPress: canSelect
                              ? () => _enterSelectionMode(
                                    prepared: prepared,
                                    effectivePlainMode: false,
                                    anchorIndex: index,
                                  )
                              : null,
                          onTap: () {
                            if (_selectionMode) {
                              if (canSelect) {
                                _toggleSelectedLine(
                                  prepared: prepared,
                                  effectivePlainMode: false,
                                  index: index,
                                );
                              }
                              return;
                            }
                            HapticFeedback.selectionClick();
                            final targetMs =
                                (line.timestamp.inMilliseconds + savedOffsetMs)
                                    .clamp(0, 86400000);
                            _userScrollPauseUntil =
                                DateTime.fromMillisecondsSinceEpoch(0);
                            if (_userScrolledAwayNotifier.value) {
                              _userScrolledAwayNotifier.value = false;
                            }
                            _activeIdxNotifier.value = index;
                            widget.onSeek(
                              Duration(milliseconds: targetMs),
                            );
                            _scrollToLine(index);
                          },
                        ),
                      );
                    },
                  ),
                ),

              // Scoped floating Back-to-Active pill (hidden during lyric selection).
              if (!effectivePlainMode && !_selectionMode)
                ValueListenableBuilder<bool>(
                  valueListenable: _userScrolledAwayNotifier,
                  builder: (context, scrolledAway, _) {
                    if (!scrolledAway) return const SizedBox.shrink();
                    return ValueListenableBuilder<int>(
                      valueListenable: _activeIdxNotifier,
                      builder: (context, activeIdx, _) {
                        if (activeIdx < 0) return const SizedBox.shrink();
                        return Positioned(
                          right: 2,
                          bottom: 10,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _userScrollPauseUntil =
                                  DateTime.fromMillisecondsSinceEpoch(0);
                              _userScrolledAwayNotifier.value = false;
                              _scrollToLine(activeIdx);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.pureControl,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(90),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 12,
                                    color: tokens.onPureControl,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Follow lyrics',
                                    style: SkiftTheme.mono(
                                      color: tokens.onPureControl,
                                      size: 12,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),

              // Floating multi-line selection bar + "Create Card" CTA
              if (_selectionMode)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 8,
                  child: _LyricsSelectionCtaBar(
                    selectedCount: _selectedIndices.length,
                    maxCount: LyricSelectionHelper.maxLines,
                    accentColor: activeAccent,
                    onCancel: _exitSelectionMode,
                    onCreateCard: () =>
                        _openShareCardSheet(prepared, effectivePlainMode),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Stateful lyric row that subscribes directly to [activeIdxListenable] and
/// ONLY rebuilds when its own `(isActive, isPast)` visual state flips.
/// Uses GPU-composited [AnimatedScale] + [AnimatedOpacity] so text never
/// reflows or shifts row heights during line transitions.
class _SyncedLyricRow extends StatefulWidget {
  const _SyncedLyricRow({
    required this.index,
    required this.line,
    required this.romanizedText,
    required this.activeIdxListenable,
    required this.positionListenable,
    required this.savedOffsetMs,
    required this.accentColor,
    this.fontScale = 1.0,
    this.textAlignment = LyricsTextAlignment.left,
    this.selectionMode = false,
    this.selectionBadgeNumber,
    this.onLongPress,
    required this.onTap,
  });

  final int index;
  final LyricLine line;
  final String romanizedText;
  final ValueListenable<int> activeIdxListenable;
  final ValueListenable<Duration> positionListenable;
  final int savedOffsetMs;
  final Color accentColor;
  final double fontScale;
  final LyricsTextAlignment textAlignment;
  final bool selectionMode;
  final int? selectionBadgeNumber;
  final VoidCallback? onLongPress;
  final VoidCallback onTap;

  @override
  State<_SyncedLyricRow> createState() => _SyncedLyricRowState();
}

class _SyncedLyricRowState extends State<_SyncedLyricRow> {
  static const double _activeScale = 1.045;
  static const double _inactiveScale = 0.97;
  static const double _baseFontSize = 26;

  late bool _isActive;
  late bool _isPast;

  @override
  void initState() {
    super.initState();
    _syncFlags();
    widget.activeIdxListenable.addListener(_onActiveIdxChanged);
  }

  @override
  void didUpdateWidget(covariant _SyncedLyricRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIdxListenable != widget.activeIdxListenable) {
      oldWidget.activeIdxListenable.removeListener(_onActiveIdxChanged);
      widget.activeIdxListenable.addListener(_onActiveIdxChanged);
    }
    if (oldWidget.index != widget.index ||
        oldWidget.activeIdxListenable != widget.activeIdxListenable) {
      _syncFlags();
    }
  }

  @override
  void dispose() {
    widget.activeIdxListenable.removeListener(_onActiveIdxChanged);
    super.dispose();
  }

  void _syncFlags() {
    final activeIdx = widget.activeIdxListenable.value;
    _isActive = widget.index == activeIdx;
    _isPast = activeIdx >= 0 && widget.index < activeIdx;
  }

  void _onActiveIdxChanged() {
    final activeIdx = widget.activeIdxListenable.value;
    final nextActive = widget.index == activeIdx;
    final nextPast = activeIdx >= 0 && widget.index < activeIdx;
    if (nextActive != _isActive || nextPast != _isPast) {
      setState(() {
        _isActive = nextActive;
        _isPast = nextPast;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final line = widget.line;
    final isActive = _isActive;
    final isPast = _isPast;

    if (line.isInstrumental) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              for (var i = 0; i < 3; i++)
                AnimatedScale(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  scale: isActive ? 1.25 : 1.0,
                  child: Container(
                    width: 6.5,
                    height: 6.5,
                    margin: const EdgeInsets.only(right: 7),
                    decoration: BoxDecoration(
                      color: isActive
                          ? widget.accentColor
                          : tokens.inkMuted.withAlpha(isPast ? 75 : 130),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final hasDistinctRoman = widget.romanizedText.isNotEmpty &&
        widget.romanizedText.toLowerCase() != line.text.toLowerCase();

    final isSelected = widget.selectionBadgeNumber != null;
    final inSelection = widget.selectionMode;

    final targetColor = inSelection
        ? (isSelected ? tokens.ink : tokens.inkMuted)
        : (isActive ? tokens.ink : tokens.ink.withAlpha(isPast ? 105 : 146));

    // Constant font size & weight prevents expensive TextPainter re-wrapping
    // across 60fps animation frames; visual emphasis is GPU-scaled via AnimatedScale.
    final scaledBase = _baseFontSize * widget.fontScale;
    final baseStyle = context.text.headlineSmall!.copyWith(
      fontSize: scaledBase,
      height: 1.23,
      letterSpacing: -.55,
      fontWeight: FontWeight.w700,
      color: targetColor,
    );

    final Widget lyricTextWidget;
    if (!inSelection && isActive && line.hasWords) {
      lyricTextWidget = _WordSyncLineText(
        words: line.words,
        textAlign: widget.textAlignment.textAlign,
        positionListenable: widget.positionListenable,
        savedOffsetMs: widget.savedOffsetMs,
        baseStyle: baseStyle,
        accentColor: widget.accentColor,
        doneColor: tokens.ink,
        pendingColor: tokens.ink.withAlpha(115),
      );
    } else {
      lyricTextWidget = TweenAnimationBuilder<Color?>(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        tween: ColorTween(end: targetColor),
        builder: (context, color, _) => Text(
          line.text,
          textAlign: widget.textAlignment.textAlign,
          style: baseStyle.copyWith(color: color ?? targetColor),
        ),
      );
    }

    final contentColumn = Column(
      crossAxisAlignment: widget.textAlignment.crossAxisAlignment,
      children: [
        lyricTextWidget,
        if (hasDistinctRoman) ...[
          const SizedBox(height: 4),
          Text(
            widget.romanizedText,
            textAlign: widget.textAlignment.textAlign,
            style: context.text.bodySmall?.copyWith(
              fontSize: 12 * widget.fontScale,
              color: (isActive || isSelected)
                  ? tokens.ink.withAlpha(205)
                  : tokens.inkMuted.withAlpha(165),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
        if (line.translation.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            line.translation,
            textAlign: widget.textAlignment.textAlign,
            style: context.text.bodySmall?.copyWith(
              fontSize: 11.5 * widget.fontScale,
              color: tokens.inkMuted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    );

    if (inSelection) {
      return GestureDetector(
        key: Key('lyrics_selectable_line_${widget.index}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? widget.accentColor.withAlpha(32)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? widget.accentColor.withAlpha(140)
                  : tokens.border.withAlpha(64),
              width: isSelected ? 1.2 : 0.7,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _SelectionBadgeDot(
                number: widget.selectionBadgeNumber,
                accentColor: widget.accentColor,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: isSelected ? 1.0 : 0.58,
                  child: contentColumn,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: FractionallySizedBox(
        widthFactor: 1 / _activeScale,
        alignment: widget.textAlignment.alignment,
        child: AnimatedScale(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: widget.textAlignment.alignment,
          scale: isActive ? _activeScale : _inactiveScale,
          child: contentColumn,
        ),
      ),
    );
  }
}

/// Scoped word-by-word karaoke renderer for ONLY the single active line.
/// Tracks the active word signature so it only rebuilds when a word boundary
/// actually changes rather than on every raw millisecond tick.
class _WordSyncLineText extends StatefulWidget {
  const _WordSyncLineText({
    required this.words,
    required this.textAlign,
    required this.positionListenable,
    required this.savedOffsetMs,
    required this.baseStyle,
    required this.accentColor,
    required this.doneColor,
    required this.pendingColor,
  });

  final List<LyricWord> words;
  final TextAlign textAlign;
  final ValueListenable<Duration> positionListenable;
  final int savedOffsetMs;
  final TextStyle baseStyle;
  final Color accentColor;
  final Color doneColor;
  final Color pendingColor;

  @override
  State<_WordSyncLineText> createState() => _WordSyncLineTextState();
}

class _WordSyncLineTextState extends State<_WordSyncLineText> {
  int _curWordMask = -1;
  int _doneCount = -1;

  @override
  void initState() {
    super.initState();
    _computeWordState();
    widget.positionListenable.addListener(_onTick);
  }

  @override
  void didUpdateWidget(covariant _WordSyncLineText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.positionListenable != widget.positionListenable) {
      oldWidget.positionListenable.removeListener(_onTick);
      widget.positionListenable.addListener(_onTick);
    }
    if (oldWidget.words != widget.words ||
        oldWidget.savedOffsetMs != widget.savedOffsetMs) {
      _computeWordState();
    }
  }

  @override
  void dispose() {
    widget.positionListenable.removeListener(_onTick);
    super.dispose();
  }

  int _effectiveWordEndMs(int index) {
    final words = widget.words;
    final ws = words[index].start.inMilliseconds;
    var we = words[index].end.inMilliseconds;
    final nextStart =
        index + 1 < words.length ? words[index + 1].start.inMilliseconds : -1;
    if (we <= ws) {
      we = nextStart > ws ? nextStart : ws + 180;
    } else if (nextStart > ws && we > nextStart) {
      // Transition cleanly to the next word on its onset instead of letting
      // two adjacent words stay highlighted simultaneously.
      we = nextStart;
    }
    return we;
  }

  (int curIdx, int doneCount) _evaluateWordState() {
    final effectivePosMs = widget.positionListenable.value.inMilliseconds -
        widget.savedOffsetMs +
        30;
    var curIdx = -1;
    var doneCount = 0;
    final words = widget.words;
    for (var i = 0; i < words.length; i++) {
      final ws = words[i].start.inMilliseconds;
      final we = _effectiveWordEndMs(i);
      if (effectivePosMs >= we) {
        doneCount++;
      } else if (effectivePosMs >= ws) {
        curIdx = i;
      }
    }
    return (curIdx, doneCount);
  }

  void _computeWordState() {
    final (cur, done) = _evaluateWordState();
    _curWordMask = cur;
    _doneCount = done;
  }

  void _onTick() {
    final (cur, done) = _evaluateWordState();
    if (cur != _curWordMask || done != _doneCount) {
      setState(() {
        _curWordMask = cur;
        _doneCount = done;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectivePosMs = widget.positionListenable.value.inMilliseconds -
        widget.savedOffsetMs +
        30;
    final curStyle = widget.baseStyle.copyWith(
      color: widget.accentColor,
    );
    final doneStyle = widget.baseStyle.copyWith(
      color: widget.doneColor,
      fontWeight: FontWeight.w700,
    );
    final pendingStyle = widget.baseStyle.copyWith(
      color: widget.pendingColor,
      fontWeight: FontWeight.w700,
    );

    final words = widget.words;
    return Text.rich(
      TextSpan(
        children: [
          for (var i = 0; i < words.length; i++)
            TextSpan(
              text: words[i].text,
              style: effectivePosMs >= _effectiveWordEndMs(i)
                  ? doneStyle
                  : (effectivePosMs >= words[i].start.inMilliseconds
                      ? curStyle
                      : pendingStyle),
            ),
        ],
      ),
      textAlign: widget.textAlign,
    );
  }
}

/// Retain render boxes only while the lazy list has them mounted.
class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({
    required this.index,
    required this.rows,
    required this.heights,
    required super.child,
  });

  final int index;
  final Map<int, RenderBox> rows;
  final Map<int, double> heights;

  @override
  _RenderMeasureHeight createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(index, rows, heights);
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.index, this.rows, this.heights);

  final int index;
  final Map<int, RenderBox> rows;
  final Map<int, double> heights;

  @override
  void performLayout() {
    super.performLayout();
    rows[index] = this;
    heights[index] = size.height;
  }

  @override
  void detach() {
    if (identical(rows[index], this)) rows.remove(index);
    super.detach();
  }
}

class _PlainLyricsView extends StatelessWidget {
  const _PlainLyricsView({
    required this.prepared,
    required this.romanize,
    required this.accentColor,
    this.fontScale = 1.0,
    this.textAlignment = LyricsTextAlignment.left,
    this.selectionMode = false,
    this.selectedIndices = const <int>[],
    this.onTapLine,
    this.onLongPressLine,
  });

  final _PreparedLyrics prepared;
  final bool romanize;
  final Color accentColor;
  final double fontScale;
  final LyricsTextAlignment textAlignment;
  final bool selectionMode;
  final List<int> selectedIndices;
  final ValueChanged<int>? onTapLine;
  final ValueChanged<int>? onLongPressLine;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final lines = prepared.plainLines;

    return ListView.builder(
      padding: EdgeInsets.only(top: 6, bottom: selectionMode ? 112 : 80),
      scrollCacheExtent: const ScrollCacheExtent.pixels(220),
      physics: SkiftScrollPhysics.sheet,
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final text = lines[index].trim();
        if (text.isEmpty) return const SizedBox(height: 16);
        final roman = romanize ? prepared.romanizedPlainAt(index) : '';
        final showRoman =
            roman.isNotEmpty && roman.toLowerCase() != text.toLowerCase();
        final rank = selectionMode ? selectedIndices.indexOf(index) : -1;
        final isSelected = rank >= 0;

        final textCol = Column(
          crossAxisAlignment: textAlignment.crossAxisAlignment,
          children: [
            Text(
              text,
              textAlign: textAlignment.textAlign,
              style: context.text.titleMedium?.copyWith(
                fontSize: 23 * fontScale,
                height: 1.32,
                letterSpacing: -.4,
                fontWeight: FontWeight.w700,
                color:
                    selectionMode && !isSelected ? tokens.inkMuted : tokens.ink,
              ),
            ),
            if (showRoman) ...[
              const SizedBox(height: 2),
              Text(
                roman,
                textAlign: textAlignment.textAlign,
                style: context.text.bodySmall?.copyWith(
                  color: tokens.inkMuted,
                  fontSize: 12 * fontScale,
                ),
              ),
            ],
          ],
        );

        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: GestureDetector(
            key: Key('lyrics_plain_line_$index'),
            behavior: HitTestBehavior.opaque,
            onTap: selectionMode ? () => onTapLine?.call(index) : null,
            onLongPress: () => onLongPressLine?.call(index),
            child: selectionMode
                ? AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? accentColor.withAlpha(30)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? accentColor.withAlpha(140)
                            : tokens.border.withAlpha(64),
                      ),
                    ),
                    child: Row(
                      children: [
                        _SelectionBadgeDot(
                          number: isSelected ? rank + 1 : null,
                          accentColor: accentColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 180),
                            opacity: isSelected ? 1.0 : 0.6,
                            child: textCol,
                          ),
                        ),
                      ],
                    ),
                  )
                : textCol,
          ),
        );
      },
    );
  }
}

class _SelectionBadgeDot extends StatelessWidget {
  const _SelectionBadgeDot({
    required this.number,
    required this.accentColor,
  });

  final int? number;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final selected = number != null;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? accentColor : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: selected ? accentColor : tokens.inkMuted.withAlpha(120),
          width: 1.4,
        ),
      ),
      child: selected
          ? Text(
              '$number',
              style: SkiftTheme.mono(
                color: const Color(0xFF101216),
                size: 10.5,
                weight: FontWeight.w800,
              ),
            )
          : null,
    );
  }
}

class _LyricsSelectionCtaBar extends StatelessWidget {
  const _LyricsSelectionCtaBar({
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
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: const Key('lyrics_share_selection_bar'),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xEE161822) : tokens.surfaceHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withAlpha(90)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(110),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            key: const Key('lyrics_cancel_selection_button'),
            onTap: onCancel,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 18,
                color: tokens.inkMuted,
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
                    color: tokens.ink,
                  ),
                ),
                Text(
                  selectedCount < maxCount
                      ? 'Tap adjacent lines to add'
                      : 'Max 4 lines selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontSize: 11,
                    color: tokens.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            key: const Key('lyrics_create_card_cta'),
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
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: Color(0xFF101216),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Create Card',
                    style: context.text.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF101216),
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

class _MiniControlPill extends StatelessWidget {
  const _MiniControlPill({
    required this.label,
    required this.active,
    required this.onTap,
    this.accentColor,
    super.key,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final accent = accentColor ?? tokens.accent;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(42, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        backgroundColor:
            active ? accent.withAlpha(45) : tokens.ink.withAlpha(18),
        foregroundColor: active ? accent : tokens.ink,
        textStyle:
            context.text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
        shape: const StadiumBorder(),
      ),
      child: Text(label),
    );
  }
}

class _LyricsOffsetDock extends StatelessWidget {
  const _LyricsOffsetDock({
    required this.offsetMs,
    required this.offsetLabel,
    required this.accentColor,
    required this.onNudge,
    required this.onReset,
  });

  final int offsetMs;
  final String offsetLabel;
  final Color accentColor;
  final ValueChanged<int> onNudge;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isMinx = tokens.isMinxM3e;
    return RepaintBoundary(
      child: Container(
        key: const Key('lyrics_offset_dock'),
        padding: EdgeInsets.symmetric(
          horizontal: isMinx ? 8 : 10,
          vertical: isMinx ? 7 : 8,
        ),
        decoration: BoxDecoration(
          color: isMinx
              ? MinxM3ePlayerPalette.dockShellFill(context)
              : tokens.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                isMinx ? MinxM3ePlayerPalette.border(context) : tokens.border,
          ),
        ),
        child: Row(
          children: [
            _OffsetBtn(label: '-0.5s', onTap: () => onNudge(-500)),
            const SizedBox(width: 5),
            _OffsetBtn(label: '-0.1s', onTap: () => onNudge(-100)),
            Expanded(
              child: MinxM3eSpringTap(
                key: const Key('lyrics_offset_reset'),
                semanticLabel: 'Reset lyrics offset',
                onTap: onReset,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      offsetLabel,
                      style: SkiftTheme.mono(
                        color: offsetMs != 0 ? accentColor : tokens.ink,
                        size: 11.5,
                        weight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      offsetMs != 0 ? 'TAP RESET' : 'OFFSET',
                      style: SkiftTheme.mono(color: tokens.inkMuted, size: 8),
                    ),
                  ],
                ),
              ),
            ),
            _OffsetBtn(label: '+0.1s', onTap: () => onNudge(100)),
            const SizedBox(width: 5),
            _OffsetBtn(label: '+0.5s', onTap: () => onNudge(500)),
          ],
        ),
      ),
    );
  }
}

class _OffsetBtn extends StatelessWidget {
  const _OffsetBtn({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isMinx = tokens.isMinxM3e;
    return MinxM3eSpringTap(
      semanticLabel: 'Adjust offset $label',
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isMinx ? 10.5 : 9,
          vertical: isMinx ? 7 : 6,
        ),
        decoration: BoxDecoration(
          color: isMinx
              ? MinxM3ePlayerPalette.tonalButtonFill(context, active: false)
              : tokens.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color:
                isMinx ? MinxM3ePlayerPalette.border(context) : tokens.border,
            width: isMinx ? 0.75 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: SkiftTheme.mono(
            color: tokens.ink,
            size: 10,
            weight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ObservableNotifier<T> extends ValueNotifier<T> {
  _ObservableNotifier(super.value);

  bool get isObserved => hasListeners;
}

class _LyricsLoadingSkeleton extends StatelessWidget {
  const _LyricsLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return const SkiftShimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonBox(width: 128, height: 24, radius: 999),
              Spacer(),
              SkeletonBox(width: 54, height: 24, radius: 999),
            ],
          ),
          SizedBox(height: 26),
          SkeletonBox(width: 240, height: 20, radius: 8),
          SizedBox(height: 18),
          SkeletonBox(width: 295, height: 26, radius: 8),
          SizedBox(height: 18),
          SkeletonBox(width: 210, height: 20, radius: 8),
          SizedBox(height: 18),
          SkeletonBox(width: 268, height: 20, radius: 8),
          SizedBox(height: 18),
          SkeletonBox(width: 184, height: 20, radius: 8),
        ],
      ),
    );
  }
}

class _LyricsEmptyState extends StatelessWidget {
  const _LyricsEmptyState({
    required this.title,
    required this.subtitle,
    required this.onRetry,
  });

  final String title;
  final String subtitle;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TyfsIcon(
              TyfsIconGlyph.lyrics,
              size: 40,
              color: tokens.inkMuted,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(height: 1.45),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              key: const Key('lyrics_retry_button'),
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: tokens.pureControl,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Retry Search',
                  style: context.text.titleSmall?.copyWith(
                    color: tokens.onPureControl,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
