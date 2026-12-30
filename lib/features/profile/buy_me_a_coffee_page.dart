import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/skift_providers.dart';
import '../../core/support/buy_me_a_coffee_service.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/inline_svg_icons.dart';
import '../../shared/widgets/jigg_icon.dart';
import '../../shared/widgets/tactile_card.dart';
import '../../shared/widgets/tyfs_icons.dart';

/// Full-screen Buy Me a Coffee support experience opened from Account & Menu.
class BuyMeACoffeePage extends ConsumerStatefulWidget {
  const BuyMeACoffeePage({super.key});

  @override
  ConsumerState<BuyMeACoffeePage> createState() => _BuyMeACoffeePageState();
}

class _BuyMeACoffeePageState extends ConsumerState<BuyMeACoffeePage> {
  static const Color _bmcYellow = Color(0xFFFFDD00);
  static const Color _bmcInk = Color(0xFF0D0C22);

  final JiggIconController _heroCupCtrl = JiggIconController();

  int _cups = 3;
  bool _isBusy = false;
  BuyMeACoffeeActionResult? _lastResult;

  @override
  void dispose() {
    _heroCupCtrl.dispose();
    super.dispose();
  }

  void _selectCups(int next) {
    final clamped = BuyMeACoffeeService.clampCoffeeCount(next);
    if (clamped == _cups) return;
    JiggFeedback.playTap(ref);
    _heroCupCtrl.jiggle();
    setState(() {
      _cups = clamped;
    });
  }

  Future<void> _handleOpenPage() async {
    if (_isBusy) return;
    JiggFeedback.playTap(ref);
    _heroCupCtrl.jiggle();
    setState(() => _isBusy = true);
    try {
      final result = await ref
          .read(buyMeACoffeeServiceProvider)
          .openSupportPage(cups: _cups);
      if (!mounted) return;
      setState(() => _lastResult = result);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleCopyLink() async {
    if (_isBusy) return;
    JiggFeedback.playTap(ref);
    setState(() => _isBusy = true);
    try {
      final result =
          await ref.read(buyMeACoffeeServiceProvider).copySupportLink();
      if (!mounted) return;
      setState(() => _lastResult = result);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleShareLink() async {
    if (_isBusy) return;
    JiggFeedback.playTap(ref);
    setState(() => _isBusy = true);
    try {
      final result =
          await ref.read(buyMeACoffeeServiceProvider).shareSupportLink();
      if (!mounted) return;
      setState(() => _lastResult = result);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _safeClose() {
    JiggFeedback.playTap(ref);
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final service = ref.watch(buyMeACoffeeServiceProvider);
    final totalUsd = BuyMeACoffeeService.estimatedUsdTotal(_cups);
    final cupWord = _cups == 1 ? 'coffee' : 'coffees';

    return Scaffold(
      key: const Key('buy_me_a_coffee_sheet'),
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Close buy me a coffee',
                    child: GestureDetector(
                      key: const Key('bmc_close_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _safeClose,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: TyfsIcon(
                            TyfsIconGlyph.chevronLeft,
                            size: 19,
                            color: tokens.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Buy me a coffee',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 36),
                physics: SkiftScrollPhysics.sheet,
                children: [
                  // 1. Official Brand Hero Card (uses assets/icons/bmc-full-logo.svg)
                  TactileCard(
                    radius: 22,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 15,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFDF6),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _bmcYellow.withAlpha(210),
                              width: 1.4,
                            ),
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SvgPicture.asset(
                                kBuyMeACoffeeFullLogoAsset,
                                key: const Key('bmc_full_logo_svg'),
                                height: 34,
                                fit: BoxFit.contain,
                                semanticsLabel: 'Buy me a coffee logo',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            JiggIcon(
                              key: const Key('bmc_hero_cup_icon'),
                              svgAsset: kBuyMeACoffeeIconAsset,
                              color: _bmcYellow,
                              preserveColors: true,
                              size: 46,
                              motion: JiggMotion.liftTilt,
                              controller: _heroCupCtrl,
                              onTap: () {},
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Keep Skift independent & ad-free',
                                    style: context.text.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    'Support Skift with a coffee and help keep streaming, lyrics, and audio tools free.',
                                    style: context.text.bodySmall?.copyWith(
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Buy Me a Coffee presets & actions
                  TactileCard(
                    radius: 20,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CHOOSE A COFFEE BOOST',
                          style: SkiftTheme.mono(
                            color: tokens.inkMuted,
                            size: 10,
                            weight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (var i = 0;
                                i < BuyMeACoffeeService.presets.length;
                                i++) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(
                                child: _CoffeePresetPill(
                                  key: Key(
                                    'bmc_preset_${BuyMeACoffeeService.presets[i].cups}',
                                  ),
                                  preset: BuyMeACoffeeService.presets[i],
                                  selected: _cups ==
                                      BuyMeACoffeeService.presets[i].cups,
                                  onTap: () => _selectCups(
                                    BuyMeACoffeeService.presets[i].cups,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.surfaceHigh,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              _StepperButton(
                                key: const Key('bmc_decrement_button'),
                                isPlus: false,
                                semanticsLabel: 'Decrease coffees',
                                enabled:
                                    _cups > BuyMeACoffeeService.minCoffeeCount,
                                onTap: () => _selectCups(_cups - 1),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '$_cups $cupWord · ~\$$totalUsd',
                                      key: const Key('bmc_cup_count_label'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Confirmed securely on buymeacoffee.com',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SkiftTheme.mono(
                                        color: tokens.inkMuted,
                                        size: 9.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              _StepperButton(
                                key: const Key('bmc_increment_button'),
                                isPlus: true,
                                semanticsLabel: 'Increase coffees',
                                enabled:
                                    _cups < BuyMeACoffeeService.maxCoffeeCount,
                                onTap: () => _selectCups(_cups + 1),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_lastResult != null) ...[
                    _StatusBanner(
                      key: const Key('bmc_status_banner'),
                      result: _lastResult!,
                      accentColor: _bmcYellow,
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('bmc_open_page_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _bmcYellow,
                        foregroundColor: _bmcInk,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _isBusy ? null : _handleOpenPage,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          buildInlineOrAssetSvg(
                            kBuyMeACoffeeIconAsset,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'Buy $_cups $cupWord (~\$$totalUsd)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall?.copyWith(
                                color: _bmcInk,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const TyfsIcon(
                            TyfsIconGlyph.arrowUpRight,
                            size: 16,
                            color: _bmcInk,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('bmc_copy_link_button'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.ink,
                            side: BorderSide(color: tokens.border),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _isBusy ? null : _handleCopyLink,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              TyfsIcon(
                                TyfsIconGlyph.copy,
                                size: 16,
                                color: tokens.ink,
                              ),
                              const SizedBox(width: 8),
                              const Flexible(
                                child: Text(
                                  'Copy link',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('bmc_share_link_button'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.ink,
                            side: BorderSide(color: tokens.border),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _isBusy ? null : _handleShareLink,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              TyfsIcon(
                                TyfsIconGlyph.share,
                                size: 16,
                                color: tokens.ink,
                              ),
                              const SizedBox(width: 8),
                              const Flexible(
                                child: Text(
                                  'Share',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Text(
                      service.validatedUrl,
                      key: const Key('bmc_target_url_label'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.mono(
                        color: tokens.inkMuted,
                        size: 10.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.result,
    required this.accentColor,
    super.key,
  });

  final BuyMeACoffeeActionResult result;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: result.isSuccess
              ? accentColor.withAlpha(180)
              : tokens.danger.withAlpha(180),
        ),
      ),
      child: Row(
        children: [
          TyfsIcon(
            TyfsIconGlyph.checkCircle,
            size: 17,
            color: result.isSuccess
                ? (tokens.isMinimal ? tokens.ink : accentColor)
                : tokens.danger,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              result.message,
              style: context.text.bodySmall?.copyWith(
                color: tokens.ink,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoffeePresetPill extends StatelessWidget {
  const _CoffeePresetPill({
    required this.preset,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final CoffeeSupportPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    const bmcYellow = Color(0xFFFFDD00);
    const bmcInk = Color(0xFF0D0C22);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
          decoration: BoxDecoration(
            color: selected ? bmcYellow : tokens.surfaceHigh,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? bmcYellow : tokens.border,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Text(
                preset.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelLarge?.copyWith(
                  color: selected ? bmcInk : tokens.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '\$${BuyMeACoffeeService.estimatedUsdTotal(preset.cups)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkiftTheme.mono(
                  color: selected ? bmcInk.withAlpha(200) : tokens.inkMuted,
                  size: 10,
                  weight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.isPlus,
    required this.semanticsLabel,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final bool isPlus;
  final String semanticsLabel;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final glyphColor = enabled ? tokens.ink : tokens.inkMuted.withAlpha(110);
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.border),
            ),
            child: CustomPaint(
              size: const Size(14, 14),
              painter: _StepperGlyphPainter(
                isPlus: isPlus,
                color: glyphColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepperGlyphPainter extends CustomPainter {
  const _StepperGlyphPainter({
    required this.isPlus,
    required this.color,
  });

  final bool isPlus;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final cx = size.width / 2;
    final cy = size.height / 2;
    const halfSpan = 5.0;

    canvas.drawLine(
      Offset(cx - halfSpan, cy),
      Offset(cx + halfSpan, cy),
      paint,
    );
    if (isPlus) {
      canvas.drawLine(
        Offset(cx, cy - halfSpan),
        Offset(cx, cy + halfSpan),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StepperGlyphPainter oldDelegate) {
    return oldDelegate.isPlus != isPlus || oldDelegate.color != color;
  }
}
