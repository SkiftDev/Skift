import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/autoeq_catalog_service.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';

const String _kFontFamily = 'Urbanist';
const Color _kChampagne = Color(0xFFEBDDC3);
const Color _kEmerald = Color(0xFF4ADE80);

/// Shared offline-first AutoEQ headphone & IEM calibration card used by both
/// Sound Presets & FX (`FxConsolePanel`) and Sound Lab's Headphone AutoEQ tool.
class AutoEqCalibrationCard extends ConsumerStatefulWidget {
  const AutoEqCalibrationCard({
    required this.cardBg,
    required this.isDark,
    required this.fg,
    required this.muted,
    required this.hairline,
    this.resultsMaxHeight = 200,
    super.key,
  });

  final Color cardBg;
  final bool isDark;
  final Color fg;
  final Color muted;
  final Color hairline;
  final double resultsMaxHeight;

  @override
  ConsumerState<AutoEqCalibrationCard> createState() =>
      _AutoEqCalibrationCardState();
}

class _AutoEqCalibrationCardState extends ConsumerState<AutoEqCalibrationCard> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _rawController = TextEditingController();

  Timer? _debounce;
  AutoEqSearchResult? _searchResult;
  bool _loadingCatalog = true;
  String? _applyingCacheKey;
  String? _statusMessage;
  bool _statusIsError = false;
  bool _showRawImporter = false;

  @override
  void initState() {
    super.initState();
    final service = ref.read(autoEqCatalogServiceProvider);
    final cached = service.trySearchCached('', limit: 25);
    if (cached != null) {
      _searchResult = cached;
      _loadingCatalog = false;
    } else {
      unawaited(_runSearch(''));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _rawController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 140), () {
      unawaited(_runSearch(value));
    });
    setState(() {});
  }

  Future<void> _runSearch(String query) async {
    final service = ref.read(autoEqCatalogServiceProvider);
    final result = await service.searchCatalog(query, limit: 25);
    if (!mounted) return;
    setState(() {
      _searchResult = result;
      _loadingCatalog = false;
    });
  }

  bool _isItemActive(AutoEqEntry? selected, AutoEqCatalogItem item) {
    if (selected == null) return false;
    if (selected.path.isNotEmpty && item.path.isNotEmpty) {
      return selected.path == item.path;
    }
    return selected.model.toLowerCase() == item.name.toLowerCase();
  }

  Future<void> _applyCatalogItem(AutoEqCatalogItem item,{bool preview=false}) async {
    final fxCtrl = ref.read(audioFxProvider.notifier);
    final current = ref.read(audioFxProvider).activeAutoEq;
    if (!preview && _isItemActive(current, item)) {
      HapticFeedback.selectionClick();
      fxCtrl.selectAutoEq(null);
      setState(() {
        _statusMessage = null;
        _statusIsError = false;
      });
      return;
    }

    if (_applyingCacheKey != null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _applyingCacheKey = item.cacheKey;
      _statusMessage = null;
      _statusIsError = false;
    });

    final service = ref.read(autoEqCatalogServiceProvider);
    final offlineMode = ref.read(appSettingsProvider).offlineMode;
    final resolution = await service.resolveProfile(
      item,
      offlineMode: offlineMode,
    );
    if (!mounted) return;

    if (resolution.ok && resolution.entry != null) {
      if(preview){
        fxCtrl.previewAutoEq(resolution.entry!);
        setState(()=>_applyingCacheKey=null);
        return;
      }
      fxCtrl.selectAutoEq(resolution.entry);
      setState(() {
        _applyingCacheKey = null;
        _statusMessage = resolution.fromOfflineCache
            ? 'Applied "${resolution.entry!.model}" from offline cache.'
            : 'Applied "${resolution.entry!.model}" and cached offline.';
        _statusIsError = false;
      });
    } else {
      setState(() {
        _applyingCacheKey = null;
        _statusMessage = resolution.error ??
            'Could not load AutoEQ profile for "${item.name}".';
        _statusIsError = true;
      });
    }
  }

  void _applyCustomRaw() {
    final raw = _rawController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _statusMessage = 'Paste a ParametricEQ.txt curve first.';
        _statusIsError = true;
      });
      return;
    }
    final entry = AutoEqCatalogService.buildEntryFromRawParametric(
      raw,
      name: 'Custom AutoEQ',
    );
    if (entry == null) {
      setState(() {
        _statusMessage =
            'No valid AutoEQ filters found (expected lines like "Filter 1: ON PK Fc 105 Hz Gain 2.4 dB Q 0.70").';
        _statusIsError = true;
      });
      return;
    }
    HapticFeedback.selectionClick();
    ref.read(audioFxProvider.notifier).selectAutoEq(entry);
    setState(() {
      _statusMessage =
          'Applied custom ParametricEQ (${entry.filters.length} filters) offline.';
      _statusIsError = false;
    });
  }

  String _formatCount(int n) {
    final s = n.toString();
    if (s.length <= 3) return s;
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      buf.write(s[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buf.write(',');
      }
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final fg = widget.fg;
    final muted = widget.muted;
    final subtle = isDark ? Colors.white.withAlpha(132) : widget.muted;
    final accent = isDark ? _kChampagne : context.tokens.accent;

    final innerFill =
        isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(8);
    final innerBorder =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(14);
    final divider = widget.hairline;

    final selected = ref.watch(audioFxProvider.select((fx) => fx.activeAutoEq));
    final stored=ref.watch(audioFxProvider.select((fx)=>fx.selectedAutoEq));
    final fxCtrl = ref.read(audioFxProvider.notifier);
    final totalCount = _searchResult?.totalCatalogCount ?? 0;
    final items = _searchResult?.items ?? const <AutoEqCatalogItem>[];
    final query = _searchController.text.trim();
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5);
    final rowExtent = 50.0 * textScale;
    final resultsListHeight =
        math.min(widget.resultsMaxHeight, items.length * rowExtent);

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if(fxCtrl.autoEqPreview!=null)...[
            Text('Preview · ${fxCtrl.autoEqPreview!.model}'),
            Wrap(children:[
              TextButton(key:const Key('autoeq_commit'),onPressed:()=>setState(fxCtrl.applyAutoEqPreview),child:const Text('Apply')),
              TextButton(key:const Key('autoeq_cancel'),onPressed:()=>setState(fxCtrl.cancelAutoEqPreview),child:const Text('Cancel')),
            ],),
          ] else if(stored!=null)
            Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[
              Switch.adaptive(key:const Key('autoeq_enable'),value:selected!=null,onChanged:fxCtrl.setAutoEqEnabled),
              const Text('Correction'),
              TextButton(key:const Key('autoeq_clone'),onPressed:() async {
                final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
                  title:const Text('Replace user EQ?'),
                  content:const Text('Copy these filters and the preamp into your user EQ, then turn off correction.'),
                  actions:[
                    TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
                    TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Replace')),
                  ],
                ),);
                if(yes==true && mounted) fxCtrl.cloneAutoEqToUserBands();
              },child:const Text('Clone to EQ'),),
            ],),
          // Clean section header matching Player Appearance frosted modal
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Row(
              children: [
                Icon(
                  Icons.headphones_rounded,
                  size: 13.5,
                  color: selected != null ? _kEmerald : muted,
                ),
                const SizedBox(width: 5.5),
                Expanded(
                  child: Text(
                    'AUTOEQ CALIBRATION',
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
                const SizedBox(width: 6),
                if (selected != null)
                  GestureDetector(
                    key: const Key('autoeq_reset_flat_button'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      fxCtrl.selectAutoEq(null);
                      setState(() {
                        _statusMessage = null;
                        _statusIsError = false;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: innerFill,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: innerBorder, width: 0.65),
                      ),
                      child: Text(
                        'Reset Flat',
                        style: context.text.labelSmall?.copyWith(
                          fontFamily: _kFontFamily,
                          color: fg,
                          fontSize: 10.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else if (totalCount > 0)
                  Text(
                    '${_formatCount(totalCount)} models',
                    style: context.text.labelSmall?.copyWith(
                      fontFamily: _kFontFamily,
                      color: subtle,
                      fontSize: 11.0,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),

          // Main Soft Frosted Platter
          Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
            decoration: BoxDecoration(
              color: widget.cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: widget.hairline,
                width: 0.65,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Active Calibrated Headphone Strip + Live Mini Frequency Curve
                if (selected != null) ...[
                  Container(
                    key: const Key('autoeq_active_profile_card'),
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                    decoration: BoxDecoration(
                      color: isDark
                          ? _kEmerald.withAlpha(24)
                          : _kEmerald.withAlpha(18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _kEmerald.withAlpha(isDark ? 115 : 102),
                        width: 0.65,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _kEmerald.withAlpha(isDark ? 36 : 24),
                                border: Border.all(
                                  color: _kEmerald.withAlpha(112),
                                  width: 0.55,
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  Icons.headphones_rounded,
                                  size: 15,
                                  color: isDark ? _kEmerald : fg,
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    selected.model,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleSmall?.copyWith(
                                      fontFamily: _kFontFamily,
                                      fontSize: 12.6,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.15,
                                      color: fg,
                                    ),
                                  ),
                                  Text(
                                    '${selected.displayAttribution} · ${selected.filters.isNotEmpty ? '${selected.filters.length} filters' : '10-band curve'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      fontFamily: _kFontFamily,
                                      fontSize: 10.6,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${selected.preamp >= 0 ? '+' : ''}${selected.preamp.toStringAsFixed(1)} dB',
                              style: context.text.labelSmall?.copyWith(
                                fontFamily: _kFontFamily,
                                color: isDark ? _kEmerald : fg,
                                fontSize: 11.0,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  ui.FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 30,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _AutoEqMiniCurvePainter(
                              bands: selected.bands,
                              accent: isDark ? _kEmerald : accent,
                              gridColor: divider,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 9),
                ],

                // Frosted Capsule Search Field
                SizedBox(
                  height: 36,
                  child: TextField(
                    key: const Key('autoeq_search_field'),
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    style: context.text.bodySmall?.copyWith(
                      fontFamily: _kFontFamily,
                      fontSize: 12.4,
                      color: fg,
                    ),
                    decoration: InputDecoration(
                      hintText: totalCount > 0
                          ? 'Search ${_formatCount(totalCount)}+ headphones & IEMs…'
                          : 'Search headphones or IEMs…',
                      hintStyle: context.text.bodySmall?.copyWith(
                        fontFamily: _kFontFamily,
                        fontSize: 11.8,
                        color: subtle,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 17,
                        color: muted,
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              key: const Key('autoeq_search_clear'),
                              tooltip: 'Clear search',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              icon: Icon(
                                Icons.cancel_rounded,
                                size: 16,
                                color: muted,
                              ),
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: innerFill,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide:
                            BorderSide(color: innerBorder, width: 0.65),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide:
                            BorderSide(color: innerBorder, width: 0.65),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide(
                          color: accent.withAlpha(isDark ? 185 : 165),
                          width: 0.95,
                        ),
                      ),
                    ),
                  ),
                ),

                // Inline status / error toast
                if (_statusMessage != null) ...[
                  const SizedBox(height: 7),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6.5,
                    ),
                    decoration: BoxDecoration(
                      color: _statusIsError
                          ? SkiftPalette.coralRed.withAlpha(isDark ? 34 : 20)
                          : _kEmerald.withAlpha(isDark ? 26 : 18),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _statusIsError
                            ? SkiftPalette.coralRed.withAlpha(135)
                            : _kEmerald.withAlpha(105),
                        width: 0.6,
                      ),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: context.text.bodySmall?.copyWith(
                        fontFamily: _kFontFamily,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w500,
                        color: _statusIsError ? SkiftPalette.coralRed : fg,
                      ),
                    ),
                  ),
                ],

                // Lazy-built Fixed-Extent Results Platter (zero shrinkWrap jank)
                const SizedBox(height: 8),
                if (_loadingCatalog)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Indexing offline AutoEQ catalog…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              fontFamily: _kFontFamily,
                              fontSize: 11.4,
                              color: muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      'No matching headphone or IEM found. Try a shorter name or import ParametricEQ.txt below.',
                      style: context.text.bodySmall?.copyWith(
                        fontFamily: _kFontFamily,
                        fontSize: 11.2,
                        color: muted,
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: innerFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: innerBorder, width: 0.65),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(11.4),
                      child: SizedBox(
                        height: resultsListHeight,
                        child: ListView.builder(
                          key: const Key('autoeq_results_list'),
                          primary: false,
                          physics: const ClampingScrollPhysics(),
                          itemExtent: rowExtent,
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final isActive = _isItemActive(selected, item);
                            final isApplying =
                                _applyingCacheKey == item.cacheKey;
                            final isLast = index == items.length - 1;

                            return Material(
                              key: Key('autoeq_result_$index'),
                              type: MaterialType.transparency,
                              child: InkWell(
                                onTap: isApplying
                                    ? null
                                    : () => unawaited(_applyCatalogItem(item)),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? (isDark
                                            ? _kEmerald.withAlpha(32)
                                            : _kEmerald.withAlpha(24))
                                        : Colors.transparent,
                                    border: isLast
                                        ? null
                                        : Border(
                                            bottom: BorderSide(
                                              color: divider,
                                              width: 0.5,
                                            ),
                                          ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                item.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: context.text.bodySmall
                                                    ?.copyWith(
                                                  fontFamily: _kFontFamily,
                                                  fontSize: 12.2,
                                                  fontWeight: isActive
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: fg,
                                                ),
                                              ),
                                              Text(
                                                item.displayAttribution,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: context.text.bodySmall
                                                    ?.copyWith(
                                                  fontFamily: _kFontFamily,
                                                  fontSize: 10.4,
                                                  color: subtle,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(key:Key('autoeq_preview_$index'),tooltip:'Preview',
                                          icon:Icon(Icons.headphones_rounded,size:18,color:accent),
                                          onPressed:isApplying?null:()=>_applyCatalogItem(item,preview:true),),
                                        GestureDetector(
                                          key: Key('autoeq_apply_$index'),
                                          behavior: HitTestBehavior.opaque,
                                          onTap: isApplying
                                              ? null
                                              : () => unawaited(
                                                    _applyCatalogItem(item),
                                                  ),
                                          child: SizedBox(
                                            width: 26,
                                            height: 26,
                                            child: Center(
                                              child: isApplying
                                                  ? SizedBox(
                                                      width: 14,
                                                      height: 14,
                                                      child:
                                                          CircularProgressIndicator(
                                                        strokeWidth: 1.8,
                                                        color: accent,
                                                      ),
                                                    )
                                                  : Icon(
                                                      isActive
                                                          ? Icons.check_rounded
                                                          : Icons
                                                              .add_circle_outline_rounded,
                                                      size: isActive ? 18 : 17,
                                                      color: isActive
                                                          ? (isDark
                                                              ? _kEmerald
                                                              : fg)
                                                          : subtle,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),

                // Clean Disclosure Row for Custom ParametricEQ.txt
                const SizedBox(height: 8),
                Divider(height: 0.5, thickness: 0.5, color: divider),
                GestureDetector(
                  key: const Key('autoeq_paste_toggle'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      setState(() => _showRawImporter = !_showRawImporter),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 1),
                    child: Row(
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 15,
                          color: muted,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'Import ParametricEQ.txt',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              fontFamily: _kFontFamily,
                              color: muted,
                              fontSize: 11.8,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Icon(
                          _showRawImporter
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 17,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                ),

                if (_showRawImporter) ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('autoeq_raw_input'),
                    controller: _rawController,
                    minLines: 3,
                    maxLines: 5,
                    style: SkiftTheme.mono(
                      color: fg,
                      size: 10.0,
                      weight: FontWeight.w500,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          'Preamp: -6.2 dB\nFilter 1: ON LSC Fc 105 Hz Gain 2.4 dB Q 0.70\nFilter 2: ON PK Fc 185 Hz Gain -3.1 dB Q 1.20',
                      hintStyle: SkiftTheme.mono(
                        color: subtle,
                        size: 9.4,
                      ),
                      filled: true,
                      fillColor: innerFill,
                      contentPadding: const EdgeInsets.all(10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            BorderSide(color: innerBorder, width: 0.65),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            BorderSide(color: innerBorder, width: 0.65),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: accent.withAlpha(185),
                          width: 0.95,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      key: const Key('autoeq_apply_raw_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _applyCustomRaw,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withAlpha(235) : fg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Apply Curve',
                          style: context.text.labelSmall?.copyWith(
                            fontFamily: _kFontFamily,
                            color: isDark
                                ? const Color(0xFF0D0E14)
                                : Colors.white,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Smooth miniature frequency-response sparkline rendering the active 10-band
/// AutoEQ curve directly inside the active headphone calibration platter.
class _AutoEqMiniCurvePainter extends CustomPainter {
  const _AutoEqMiniCurvePainter({
    required this.bands,
    required this.accent,
    required this.gridColor,
  });

  final List<double> bands;
  final Color accent;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || bands.isEmpty) return;

    final midY = size.height * 0.5;
    final zeroPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.7;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), zeroPaint);

    final n = bands.length;
    var maxAbs = 4.0;
    for (final b in bands) {
      maxAbs = math.max(maxAbs, b.abs());
    }
    const padY = 3.0;
    final halfH = (size.height * 0.5) - padY;

    final points = <Offset>[
      for (var i = 0; i < n; i++)
        Offset(
          n == 1 ? size.width * 0.5 : (i / (n - 1)) * size.width,
          midY - (bands[i].clamp(-maxAbs, maxAbs) / maxAbs) * halfH,
        ),
    ];

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final cx = (p0.dx + p1.dx) * 0.5;
      path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(path)
      ..lineTo(points.last.dx, midY)
      ..lineTo(points.first.dx, midY)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accent.withAlpha(64),
          accent.withAlpha(10),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(_AutoEqMiniCurvePainter oldDelegate) {
    return oldDelegate.bands != bands ||
        oldDelegate.accent != accent ||
        oldDelegate.gridColor != gridColor;
  }
}
