import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_models.dart';
import '../../core/auth/qr_auth_service.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/inline_svg_icons.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/qr_code_painter.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../../shared/widgets/tyfs_widgets.dart';

enum _QrModalStep { scan, confirm, done }

enum _QrModalMode { approveDevice, webPortalQr }

/// Cross-device QR login sheet implementing the exact 3-step approval flow from
/// `.skift_web-reference-only` (`studio.php` + `assets/js/qr-auth.js` + `api-qr-auth.php`):
/// 1. Scan/paste QR URL or enter the 6-character pairing code (`XXX-XXX`) -> `inspect`
/// 2. Review requesting device, IP, and countdown -> `decide` (`approve` / `cancel`)
/// 3. Confirmation state ("Device signed in!")
///
/// Also provides a "Web QR" view rendering a scannable ISO/IEC 18004 EC-H QR code
/// pointing to `https://larrbi.app/login.php?qr=1` so users can launch QR sign-in on
/// another browser quickly.
class QrDeviceLoginSheet extends ConsumerStatefulWidget {
  const QrDeviceLoginSheet({super.key});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => const QrDeviceLoginSheet(),
        transitionsBuilder: (_, anim, __, child) {
          final curved = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  ConsumerState<QrDeviceLoginSheet> createState() => _QrDeviceLoginSheetState();
}

class _QrDeviceLoginSheetState extends ConsumerState<QrDeviceLoginSheet> {
  final TextEditingController _codeController = TextEditingController();
  final FocusNode _codeFocus = FocusNode();

  _QrModalMode _mode = _QrModalMode.approveDevice;
  _QrModalStep _step = _QrModalStep.scan;

  bool _isBusy = false;
  bool _pastedFeedback = false;
  bool _copiedWebUrl = false;
  String? _error;

  QrSessionInspection? _inspection;
  int _remainingSeconds = 0;
  Timer? _countdownTimer;

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _codeController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _startCountdown(int seconds) {
    _countdownTimer?.cancel();
    setState(() => _remainingSeconds = seconds.clamp(0, 900));
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
          _step = _QrModalStep.scan;
          _inspection = null;
          _error =
              'This QR code has expired. Refresh the QR code on the other device and try again.';
        });
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  void _handleCodeInputChanged(String raw) {
    final formatted = QrCodePayloadParser.formatPairingInput(raw);
    if (formatted != raw) {
      _codeController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    if (_error != null) {
      setState(() => _error = null);
    } else {
      setState(() {});
    }
  }

  Future<void> _pasteFromClipboard() async {
    JiggFeedback.playTap(ref);
    setState(() => _error = null);
    try {
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = (clip?.text ?? '').trim();
      if (!mounted) return;
      if (raw.isEmpty) {
        setState(() {
          _error =
              'Clipboard is empty. Copy the 6-character code or QR link from the other device.';
        });
        return;
      }
      final parsed = QrCodePayloadParser.parseInput(raw);
      if (parsed == null) {
        setState(() {
          _error =
              'Clipboard did not contain a valid 6-character pairing code or Skift QR link.';
        });
        return;
      }

      if (parsed.isShortCode && parsed.formattedShortCode != null) {
        _codeController.value = TextEditingValue(
          text: parsed.formattedShortCode!,
          selection: TextSelection.collapsed(
            offset: parsed.formattedShortCode!.length,
          ),
        );
        setState(() => _pastedFeedback = true);
        Future<void>.delayed(const Duration(milliseconds: 1400), () {
          if (mounted) setState(() => _pastedFeedback = false);
        });
        return;
      }

      // Full QR URL or raw QR session token -> inspect directly!
      await _inspectToken(raw);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Could not read clipboard — paste or type the 6-character code below.';
      });
    }
  }

  Future<void> _inspectToken(String rawInput) async {
    if (_isBusy) return;
    final session = ref.read(authProvider).session;
    if (session == null) {
      setState(() {
        _error =
            'Please sign in on this device first before approving a QR login.';
      });
      return;
    }

    final parsed = QrCodePayloadParser.parseInput(rawInput);
    if (parsed == null) {
      setState(() {
        _error =
            'Please enter the 6-character pairing code shown beneath the QR code.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _error = null;
    });

    try {
      final qrService = ref.read(qrAuthServiceProvider);
      final result = await qrService.inspectCode(
        session: session,
        rawCodeOrUrl: rawInput,
      );
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _inspection = result;
        _step = _QrModalStep.confirm;
      });
      _startCountdown(result.expiresIn);
    } on SkiftAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _error = 'Could not verify QR code. Check your connection.';
      });
    }
  }

  Future<void> _sendDecision({required bool approve}) async {
    final inspection = _inspection;
    final session = ref.read(authProvider).session;
    if (_isBusy || inspection == null || session == null) return;

    JiggFeedback.playTap(ref);
    setState(() {
      _isBusy = true;
      _error = null;
    });

    try {
      final qrService = ref.read(qrAuthServiceProvider);
      await qrService.decideSession(
        session: session,
        inspection: inspection,
        approve: approve,
      );
      if (!mounted) return;
      _countdownTimer?.cancel();
      if (approve) {
        setState(() {
          _isBusy = false;
          _step = _QrModalStep.done;
        });
      } else {
        Navigator.of(context).maybePop();
      }
    } on SkiftAuthException catch (e) {
      if (!mounted) return;
      _countdownTimer?.cancel();
      setState(() {
        _isBusy = false;
        _inspection = null;
        _step = _QrModalStep.scan;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _error = 'Network error sending confirmation.';
      });
    }
  }

  void _resetForAnotherDevice() {
    JiggFeedback.playTap(ref);
    _countdownTimer?.cancel();
    _codeController.clear();
    setState(() {
      _inspection = null;
      _error = null;
      _step = _QrModalStep.scan;
      _mode = _QrModalMode.approveDevice;
    });
  }

  String _formatCountdown(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String get _headerTitle => switch (_step) {
        _QrModalStep.scan => 'Sign in another device',
        _QrModalStep.confirm => 'Approve sign in',
        _QrModalStep.done => 'Device signed in',
      };

  String get _headerSubtitle => switch (_step) {
        _QrModalStep.scan =>
          'Paste a Skift QR link or enter the 6-character pairing code from the login screen.',
        _QrModalStep.confirm =>
          'Confirm the requesting device before granting access to your Cloud account.',
        _QrModalStep.done => 'Your Cloud session has been synced securely.',
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final qrService = ref.read(qrAuthServiceProvider);
    final charCount = QrCodePayloadParser.pairingCharCount(_codeController.text);
    final isCodeReady = charCount == 6;

    return Scaffold(
      key: const Key('qr_device_login_sheet'),
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: SkiftPalette.iceCyan.withAlpha(30),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: SkiftPalette.iceCyan.withAlpha(90),
                      ),
                    ),
                    child: Center(
                      child: buildInlineOrAssetSvg(
                        kQrCodeIconAsset,
                        size: 20,
                        colorFilter: const ColorFilter.mode(
                          SkiftPalette.iceCyan,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _headerTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Close QR device login',
                    child: GestureDetector(
                      key: const Key('qr_login_close_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        JiggFeedback.playTap(ref);
                        Navigator.of(context).maybePop();
                      },
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tokens.surface,
                          border: Border.all(color: tokens.border),
                        ),
                        child: Center(
                          child: TyfsIcon(
                            TyfsIconGlyph.close,
                            size: 16,
                            color: tokens.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
                physics: SkiftScrollPhysics.sheet,
                children: [
                  Text(
                    _headerSubtitle,
                    style: context.text.bodyMedium?.copyWith(
                      color: tokens.inkMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Mode switcher on Step 1
                  if (_step == _QrModalStep.scan) ...[
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: tokens.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _QrModeTab(
                              key: const Key('qr_mode_approve_tab'),
                              label: 'Approve Device',
                              selected: _mode == _QrModalMode.approveDevice,
                              onTap: () {
                                JiggFeedback.playTap(ref);
                                setState(() {
                                  _mode = _QrModalMode.approveDevice;
                                  _error = null;
                                });
                              },
                            ),
                          ),
                          Expanded(
                            child: _QrModeTab(
                              key: const Key('qr_mode_web_qr_tab'),
                              label: 'Web Login QR',
                              selected: _mode == _QrModalMode.webPortalQr,
                              onTap: () {
                                JiggFeedback.playTap(ref);
                                setState(() {
                                  _mode = _QrModalMode.webPortalQr;
                                  _error = null;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (_error != null) ...[
                    Container(
                      key: const Key('qr_login_error_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: SkiftPalette.coralRed.withAlpha(24),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: SkiftPalette.coralRed.withAlpha(110),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: SkiftPalette.coralRed,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error!,
                              style: context.text.bodySmall?.copyWith(
                                color: SkiftPalette.coralRed,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (_step == _QrModalStep.scan &&
                      _mode == _QrModalMode.approveDevice)
                    _buildScanStep(
                      context,
                      tokens: tokens,
                      charCount: charCount,
                      isCodeReady: isCodeReady,
                    )
                  else if (_step == _QrModalStep.scan &&
                      _mode == _QrModalMode.webPortalQr)
                    _buildWebPortalQrView(
                      context,
                      tokens: tokens,
                      qrUrl: qrService.webQrLoginUrl,
                    )
                  else if (_step == _QrModalStep.confirm && _inspection != null)
                    _buildConfirmStep(
                      context,
                      tokens: tokens,
                      user: user,
                      inspection: _inspection!,
                    )
                  else if (_step == _QrModalStep.done && _inspection != null)
                    _buildDoneStep(
                      context,
                      tokens: tokens,
                      user: user,
                      inspection: _inspection!,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScanStep(
    BuildContext context, {
    required SkiftThemeTokens tokens,
    required int charCount,
    required bool isCodeReady,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Reticle stage card (mirrors studio.php qrStageCard)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'QR LINK OR SCANNED TOKEN',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: tokens.inkMuted,
                        size: 9.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: SkiftPalette.iceCyan.withAlpha(24),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'STEP 1 OF 2',
                      style: SkiftTheme.mono(
                        color: SkiftPalette.iceCyan,
                        size: 8.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Corner-bracket QR viewfinder card
              GestureDetector(
                key: const Key('qr_paste_stage_button'),
                behavior: HitTestBehavior.opaque,
                onTap: _isBusy ? null : _pasteFromClipboard,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 22,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surfaceHigh,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: tokens.accent.withAlpha(75),
                    ),
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 60,
                        height: 60,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: const Size.square(60),
                              painter: _ReticleCornerPainter(
                                color: tokens.accent,
                              ),
                            ),
                            buildInlineOrAssetSvg(
                              kQrCodeIconAsset,
                              size: 28,
                              colorFilter: ColorFilter.mode(
                                tokens.ink,
                                BlendMode.srcIn,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _pastedFeedback
                            ? 'Pairing code pasted!'
                            : 'Tap to paste QR link or code',
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Accepts sign-in URLs or 6-character codes',
                        textAlign: TextAlign.center,
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Manual 6-character pairing code section (exact mirror of qr-auth.js)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '6-CHARACTER PAIRING CODE',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: tokens.inkMuted,
                        size: 9.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCodeReady
                          ? const Color(0xFF4ADE80)
                          : tokens.inkMuted.withAlpha(110),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$charCount / 6',
                    key: const Key('qr_code_count_label'),
                    style: SkiftTheme.mono(
                      color: isCodeReady
                          ? const Color(0xFF4ADE80)
                          : tokens.inkMuted,
                      size: 10,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: TextField(
                        key: const Key('qr_manual_code_field'),
                        controller: _codeController,
                        focusNode: _codeFocus,
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        textAlignVertical: TextAlignVertical.center,
                        onChanged: _handleCodeInputChanged,
                        onSubmitted: (_) {
                          if (isCodeReady) _inspectToken(_codeController.text);
                        },
                        style: SkiftTheme.mono(
                          color: tokens.ink,
                          size: 17,
                          weight: FontWeight.w800,
                        ).copyWith(letterSpacing: 2.6, height: 1.15),
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                          isDense: true,
                          constraints: const BoxConstraints.tightFor(height: 46),
                          hintText: 'XXX-XXX',
                          hintStyle: SkiftTheme.mono(
                            color: tokens.inkMuted.withAlpha(110),
                            size: 17,
                            weight: FontWeight.w700,
                          ).copyWith(letterSpacing: 2.6, height: 1.15),
                          filled: true,
                          fillColor: tokens.surfaceHigh,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: tokens.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: isCodeReady
                                  ? tokens.accent.withAlpha(160)
                                  : tokens.border,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: tokens.accent,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: 'Paste pairing code',
                    child: GestureDetector(
                      key: const Key('qr_paste_code_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _isBusy ? null : _pasteFromClipboard,
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        decoration: BoxDecoration(
                          color: tokens.surfaceHigh,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: tokens.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            buildInlineOrAssetSvg(
                              kClipboardPasteIconAsset,
                              key: const Key('qr_paste_icon_svg'),
                              size: 16,
                              colorFilter: ColorFilter.mode(
                                _pastedFeedback
                                    ? const Color(0xFF4ADE80)
                                    : tokens.ink,
                                BlendMode.srcIn,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _pastedFeedback ? 'Pasted' : 'Paste',
                              style: context.text.titleSmall?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                height: 1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('qr_verify_code_button'),
                  onPressed: _isBusy
                      ? null
                      : () => _inspectToken(_codeController.text),
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.accent,
                    foregroundColor: tokens.onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isBusy
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: tokens.onAccent,
                          ),
                        )
                      : const Text(
                          'Verify & Continue',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Helper instructions
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.surface.withAlpha(180),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: tokens.inkMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'On your desktop or another browser, open Skift -> Sign In -> Sign in with QR to get a live 6-character code.',
                  style: context.text.bodySmall?.copyWith(
                    color: tokens.inkMuted,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWebPortalQrView(
    BuildContext context, {
    required SkiftThemeTokens tokens,
    required String qrUrl,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        children: [
          SkiftQrCodeView(
            key: const Key('qr_web_portal_code'),
            data: qrUrl,
            size: 204,
            accentColor: tokens.accent,
          ),
          const SizedBox(height: 16),
          Text(
            'Open Skift Web QR Sign-In',
            style: context.text.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Scan this QR with another device or copy the URL to launch the QR login screen, then switch back to "Approve Device" to authorize it.',
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: tokens.inkMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.surfaceHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    qrUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: tokens.ink,
                      size: 11,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  key: const Key('qr_copy_web_url_button'),
                  onTap: () async {
                    JiggFeedback.playTap(ref);
                    await Clipboard.setData(ClipboardData(text: qrUrl));
                    if (!mounted) return;
                    setState(() => _copiedWebUrl = true);
                    Future<void>.delayed(const Duration(milliseconds: 1400), () {
                      if (mounted) setState(() => _copiedWebUrl = false);
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accent.withAlpha(32),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _copiedWebUrl ? 'Copied' : 'Copy',
                      style: SkiftTheme.mono(
                        color: tokens.accent,
                        size: 10,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmStep(
    BuildContext context, {
    required SkiftThemeTokens tokens,
    required SkiftUser? user,
    required QrSessionInspection inspection,
  }) {
    return Container(
      key: const Key('qr_confirm_step'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (user != null) ...[
            Row(
              children: [
                TyfsAvatarBadge(
                  size: 44,
                  initials: user.initials,
                  imageUrl: user.avatarUrl,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        user.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: tokens.border),
            const SizedBox(height: 14),
          ],
          _ConfirmMetaRow(
            label: 'New device',
            value: inspection.device,
          ),
          const SizedBox(height: 10),
          _ConfirmMetaRow(
            label: 'IP address',
            value: inspection.ip.isNotEmpty ? inspection.ip : 'Local network',
            mono: true,
          ),
          const SizedBox(height: 10),
          _ConfirmMetaRow(
            label: 'Pairing code',
            value: inspection.shortCode,
            mono: true,
          ),
          const SizedBox(height: 10),
          _ConfirmMetaRow(
            label: 'Expires in',
            value: _formatCountdown(_remainingSeconds),
            mono: true,
            accent: _remainingSeconds <= 30
                ? SkiftPalette.coralRed
                : SkiftPalette.iceCyan,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('qr_approve_button'),
              onPressed: _isBusy ? null : () => _sendDecision(approve: true),
              style: FilledButton.styleFrom(
                backgroundColor: tokens.accent,
                foregroundColor: tokens.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isBusy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: tokens.onAccent,
                      ),
                    )
                  : const Text(
                      'Approve sign in',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              key: const Key('qr_decline_button'),
              onPressed: _isBusy ? null : () => _sendDecision(approve: false),
              style: OutlinedButton.styleFrom(
                foregroundColor: SkiftPalette.coralRed,
                side: BorderSide(
                  color: SkiftPalette.coralRed.withAlpha(120),
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Decline',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDoneStep(
    BuildContext context, {
    required SkiftThemeTokens tokens,
    required SkiftUser? user,
    required QrSessionInspection inspection,
  }) {
    return Container(
      key: const Key('qr_done_step'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF4ADE80).withAlpha(28),
              border: Border.all(
                color: const Color(0xFF4ADE80).withAlpha(120),
              ),
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 30,
              color: Color(0xFF4ADE80),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Device signed in!',
            style: context.text.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${inspection.device} is now signed in as ${user?.email ?? 'your Cloud account'}.',
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: tokens.inkMuted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('qr_done_close_button'),
              onPressed: () {
                JiggFeedback.playTap(ref);
                Navigator.of(context).maybePop();
              },
              style: FilledButton.styleFrom(
                backgroundColor: tokens.accent,
                foregroundColor: tokens.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Done',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            key: const Key('qr_link_another_button'),
            onPressed: _resetForAnotherDevice,
            child: Text(
              'Link another device',
              style: context.text.titleSmall?.copyWith(
                color: tokens.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QrModeTab extends StatelessWidget {
  const _QrModeTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? tokens.surfaceHigh : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected ? Border.all(color: tokens.border) : null,
        ),
        child: Center(
          child: Text(
            label,
            style: context.text.titleSmall?.copyWith(
              color: selected ? tokens.ink : tokens.inkMuted,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ConfirmMetaRow extends StatelessWidget {
  const _ConfirmMetaRow({
    required this.label,
    required this.value,
    this.mono = false,
    this.accent,
  });

  final String label;
  final String value;
  final bool mono;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: [
        Text(
          label,
          style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mono
                ? SkiftTheme.mono(
                    color: accent ?? tokens.ink,
                    size: 12,
                    weight: FontWeight.w700,
                  )
                : context.text.titleSmall?.copyWith(
                    color: accent ?? tokens.ink,
                    fontWeight: FontWeight.w700,
                  ),
          ),
        ),
      ],
    );
  }
}

class _ReticleCornerPainter extends CustomPainter {
  const _ReticleCornerPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    const len = 13.0;
    const r = 6.0;
    final w = size.width;
    final h = size.height;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(len, 0),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(w - len, 0)
        ..lineTo(w - r, 0)
        ..quadraticBezierTo(w, 0, w, r)
        ..lineTo(w, len),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, h - len)
        ..lineTo(0, h - r)
        ..quadraticBezierTo(0, h, r, h)
        ..lineTo(len, h),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(w - len, h)
        ..lineTo(w - r, h)
        ..quadraticBezierTo(w, h, w, h - r)
        ..lineTo(w, h - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ReticleCornerPainter oldDelegate) =>
      oldDelegate.color != color;
}
