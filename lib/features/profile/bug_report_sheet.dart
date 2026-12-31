import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/audio_output_service.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/support/bug_report_service.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/skift_luxury_switch.dart';

/// Full-height modal sheet allowing users to report bugs with optional
/// privacy-safe app & audio/DSP diagnostics submitted to Supabase.
class BugReportSheet extends ConsumerStatefulWidget {
  const BugReportSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const BugReportSheet(),
    );
  }

  @override
  ConsumerState<BugReportSheet> createState() => _BugReportSheetState();
}

class _BugReportSheetState extends ConsumerState<BugReportSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  BugReportCategory _category = BugReportCategory.bug;
  bool _includeDiagnostics = true;
  bool _showDiagnosticsPreview = false;
  bool _submitting = false;
  bool _submitted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final email = ref.read(authProvider).session?.user.email ?? '';
    if (email.trim().isNotEmpty) {
      _emailCtrl.text = email.trim();
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _buildDiagnostics() {
    return BugReportService.collectDiagnostics(
      settings: ref.read(appSettingsProvider),
      themeMode: ref.read(themeModeProvider),
      fx: ref.read(audioFxProvider),
      output: ref.read(audioOutputProvider),
      playback: ref.read(audioControllerProvider),
    );
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final titleErr = BugReportService.validateTitle(_titleCtrl.text);
    final descErr = BugReportService.validateDescription(_descCtrl.text);
    if (titleErr != null || descErr != null) {
      setState(() => _error = titleErr ?? descErr);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final auth = ref.read(authProvider);
    final session = auth.session;
    final settings = ref.read(appSettingsProvider);
    final diagnostics =
        _includeDiagnostics ? _buildDiagnostics() : const <String, dynamic>{};

    final payload = BugReportPayload(
      category: _category,
      title: _titleCtrl.text,
      description: _descCtrl.text,
      reporterEmail: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text,
      userId: session?.user.id,
      appVersion: BugReportService.currentAppVersion(),
      platform: BugReportService.currentPlatformLabel(),
      uiStyle: settings.uiStyle.id,
      includeDiagnostics: _includeDiagnostics,
      diagnostics: diagnostics,
    );

    final result = await ref
        .read(bugReportServiceProvider)
        .submit(payload, session: session);

    if (!mounted) return;
    if (result.ok) {
      HapticFeedback.mediumImpact();
      setState(() {
        _submitting = false;
        _submitted = true;
      });
    } else {
      setState(() {
        _submitting = false;
        _error = result.errorMessage ?? 'Could not submit report.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final surface = isDark ? const Color(0xFF15161B) : const Color(0xFFF6F6F9);
    final card = isDark ? const Color(0xFF1E2027) : Colors.white;
    final border =
        isDark ? Colors.white.withAlpha(22) : Colors.black.withAlpha(16);

    InputDecoration fieldDecoration(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 14),
          filled: true,
          fillColor: card,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: tokens.accent.withAlpha(190)),
          ),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        key: const Key('bug_report_sheet'),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border.all(color: border, width: 0.75),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.inkMuted.withAlpha(90),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 10, 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.bug_report_rounded,
                      color: tokens.accent,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Report a bug',
                        style: context.text.titleLarge?.copyWith(
                          color: tokens.ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: tokens.inkMuted),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: _submitted
                    ? _buildSuccess(context, tokens)
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Category',
                              style: context.text.labelLarge?.copyWith(
                                color: tokens.inkMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final cat in BugReportCategory.values)
                                  Builder(
                                    builder: (context) {
                                      final isSelected = _category == cat;
                                      final selectedBg = tokens.accent;
                                      final selectedFg =
                                          selectedBg.computeLuminance() > 0.45
                                              ? const Color(0xFF0E0F12)
                                              : Colors.white;
                                      return ChoiceChip(
                                        key: Key('bug_category_${cat.id}'),
                                        label: Text(cat.label),
                                        selected: isSelected,
                                        selectedColor: selectedBg,
                                        backgroundColor: card,
                                        checkmarkColor: selectedFg,
                                        side: BorderSide(
                                          color: isSelected
                                              ? selectedBg
                                              : border,
                                        ),
                                        labelStyle: TextStyle(
                                          color: isSelected
                                              ? selectedFg
                                              : tokens.ink,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                        onSelected: (_) {
                                          HapticFeedback.selectionClick();
                                          setState(() => _category = cat);
                                        },
                                      );
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              key: const Key('bug_report_title_input'),
                              controller: _titleCtrl,
                              maxLength: BugReportService.maxTitleLength,
                              textInputAction: TextInputAction.next,
                              style: TextStyle(color: tokens.ink, fontSize: 14.5),
                              decoration: fieldDecoration(
                                'Short summary (e.g. EQ knob jumps)',
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              key: const Key('bug_report_description_input'),
                              controller: _descCtrl,
                              maxLines: 5,
                              minLines: 4,
                              maxLength: BugReportService.maxDescriptionLength,
                              style: TextStyle(color: tokens.ink, fontSize: 14),
                              decoration: fieldDecoration(
                                'What happened? Steps to reproduce help a lot.',
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              key: const Key('bug_report_email_input'),
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.done,
                              style: TextStyle(color: tokens.ink, fontSize: 14),
                              decoration: fieldDecoration(
                                'Contact email (optional)',
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: card,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Include diagnostics',
                                              style: context.text.bodyMedium
                                                  ?.copyWith(
                                                color: tokens.ink,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'App version, theme, audio output & DSP flags. No songs, paths, or tokens.',
                                              style: context.text.bodySmall
                                                  ?.copyWith(
                                                color: tokens.inkMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      SkiftLuxurySwitch(
                                        key: const Key(
                                          'bug_report_diagnostics_switch',
                                        ),
                                        value: _includeDiagnostics,
                                        compact: true,
                                        semanticsLabel: 'Include diagnostics',
                                        onChanged: (v) => setState(
                                          () => _includeDiagnostics = v,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_includeDiagnostics) ...[
                                    const SizedBox(height: 8),
                                    GestureDetector(
                                      key: const Key(
                                        'bug_report_preview_toggle',
                                      ),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => setState(
                                        () => _showDiagnosticsPreview =
                                            !_showDiagnosticsPreview,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            _showDiagnosticsPreview
                                                ? Icons.expand_less_rounded
                                                : Icons.expand_more_rounded,
                                            size: 18,
                                            color: tokens.accent,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _showDiagnosticsPreview
                                                ? 'Hide payload preview'
                                                : 'Preview diagnostics',
                                            style: context.text.labelMedium
                                                ?.copyWith(
                                              color: tokens.accent,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_showDiagnosticsPreview) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: surface,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: SelectableText(
                                          const JsonEncoder.withIndent('  ')
                                              .convert(_buildDiagnostics()),
                                          style: SkiftTheme.mono(
                                            color: tokens.inkMuted,
                                            size: 10.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                key: const Key('bug_report_error_banner'),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent.withAlpha(28),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.redAccent.withAlpha(110),
                                  ),
                                ),
                                child: Text(
                                  _error!,
                                  style: context.text.bodySmall?.copyWith(
                                    color: isDark
                                        ? const Color(0xFFFFB4AB)
                                        : const Color(0xFF93000A),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            SizedBox(
                              height: 48,
                              child: FilledButton.icon(
                                key: const Key('bug_report_submit_button'),
                                onPressed: _submitting ? null : _submit,
                                icon: _submitting
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.send_rounded, size: 18),
                                label: Text(
                                  _submitting
                                      ? 'Submitting…'
                                      : 'Submit report',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuccess(BuildContext context, SkiftThemeTokens tokens) {
    return Padding(
      key: const Key('bug_report_success_view'),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_rounded,
            size: 54,
            color: tokens.accent,
          ),
          const SizedBox(height: 12),
          Text(
            'Report sent',
            style: context.text.titleLarge?.copyWith(
              color: tokens.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Thanks! Your bug report and diagnostics were submitted to the developer.',
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(color: tokens.inkMuted),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}
