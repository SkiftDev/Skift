import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/inline_svg_icons.dart';

/// Supported Philippine direct donation methods with a ₱1 minimum amount.
enum LocalDonationChannelId {
  gcash,
  maya,
  bankTransfer,
}

/// Centralized configuration for a local Philippine donation option.
///
/// NOTE: All pre-populated account numbers, names, and QR payloads below are
/// placeholder sample values (`isPlaceholder == true`) intended to be replaced
/// with verified creator details before release.
class LocalDonationChannel {
  const LocalDonationChannel({
    required this.id,
    required this.name,
    required this.shortTabLabel,
    required this.subtitle,
    required this.networkLabel,
    required this.accountName,
    required this.accountNumberDisplay,
    required this.accountNumberRaw,
    required this.referenceNote,
    required this.qrSeed,
    required this.iconSvgAsset,
    required this.accentColor,
    required this.accentInk,
    this.fullLogoSvgAsset,
    this.logoBannerBackground,
    this.extraDetailLabel,
    this.extraDetailValue,
    this.isPlaceholder = true,
  });

  final LocalDonationChannelId id;
  final String name;
  final String shortTabLabel;
  final String subtitle;
  final String networkLabel;
  final String accountName;
  final String accountNumberDisplay;
  final String accountNumberRaw;
  final String referenceNote;
  final String qrSeed;
  final String iconSvgAsset;
  final String? fullLogoSvgAsset;
  final Color? logoBannerBackground;
  final Color accentColor;
  final Color accentInk;
  final String? extraDetailLabel;
  final String? extraDetailValue;
  final bool isPlaceholder;

  String buildCopyableSummary({required double amountPhp}) {
    final amountText = LocalDonationConfig.formatPhp(amountPhp);
    final buffer = StringBuffer()
      ..writeln('Skift Support — $name ($networkLabel)')
      ..writeln('Account Name: $accountName')
      ..writeln('Account / Mobile No.: $accountNumberRaw');
    if (extraDetailLabel != null && extraDetailValue != null) {
      buffer.writeln('$extraDetailLabel: $extraDetailValue');
    }
    buffer
      ..writeln('Amount: $amountText')
      ..write('Note: $referenceNote');
    return buffer.toString();
  }
}

/// Validation result for a user-entered Philippine Peso donation amount.
class PhpAmountValidation {
  const PhpAmountValidation({
    required this.isValid,
    this.amount,
    this.errorMessage,
  });

  final bool isValid;
  final double? amount;
  final String? errorMessage;
}

/// Single source of truth for Philippine direct donation rules, presets,
/// placeholder channel info, and amount validation (₱1 minimum).
class LocalDonationConfig {
  const LocalDonationConfig._();

  static const double minPhpAmount = 1.0;
  static const double maxPhpAmount = 500000.0;

  static const List<int> quickPhpPresets = <int>[1, 20, 50, 100, 250];

  static const List<LocalDonationChannel> channels = <LocalDonationChannel>[
    LocalDonationChannel(
      id: LocalDonationChannelId.gcash,
      name: 'GCash',
      shortTabLabel: 'GCash',
      subtitle: 'Instant PH e-wallet & QR Ph',
      networkLabel: 'GCash Mobile Wallet',
      accountName: 'Skift Audio (Sample)',
      accountNumberDisplay: '0917 842 6190',
      accountNumberRaw: '09178426190',
      referenceNote: 'Skift Support',
      qrSeed:
          '00020101021127580012com.p2pqrpay0111GXCHPHM2XXX0211091784261905204601653036085802PH5912LARRBI AUDIO6006MANILA6304GC01',
      iconSvgAsset: kGcashIconAsset,
      fullLogoSvgAsset: kGcashLogoAsset,
      logoBannerBackground: Color(0xFFFFFFFF),
      accentColor: Color(0xFF007CFF),
      accentInk: Color(0xFFFFFFFF),
      isPlaceholder: true,
    ),
    LocalDonationChannel(
      id: LocalDonationChannelId.maya,
      name: 'Maya',
      shortTabLabel: 'Maya',
      subtitle: 'Maya wallet & QR Ph transfer',
      networkLabel: 'Maya Wallet / QR Ph',
      accountName: 'Skift Audio (Sample)',
      accountNumberDisplay: '0998 514 2736',
      accountNumberRaw: '09985142736',
      referenceNote: 'Skift Support',
      qrSeed:
          '00020101021127580012com.p2pqrpay0111PAPHPHM1XXX0211099851427365204601653036085802PH5912LARRBI AUDIO6006MANILA6304MY02',
      iconSvgAsset: kMayaIconAsset,
      fullLogoSvgAsset: kMayaLogoAsset,
      logoBannerBackground: Color(0xFF0F2330),
      accentColor: Color(0xFF1FBF6A),
      accentInk: Color(0xFF052012),
      isPlaceholder: true,
    ),
    LocalDonationChannel(
      id: LocalDonationChannelId.bankTransfer,
      name: 'Bank Transfer',
      shortTabLabel: 'Bank',
      subtitle: 'InstaPay / PESONet local bank',
      networkLabel: 'BPI · InstaPay / PESONet',
      accountName: 'Skift Audio Studio (Sample)',
      accountNumberDisplay: '4089 1624 7531',
      accountNumberRaw: '408916247531',
      referenceNote: 'Skift Support',
      qrSeed:
          '00020101021127600012com.p2pqrpay0111BOPIPHMMXXX02124089162475315204601653036085802PH5912LARRBI AUDIO6006MANILA6304BK03',
      iconSvgAsset: kBankTransferIconAsset,
      accentColor: Color(0xFF6446F2),
      accentInk: Color(0xFFFFFFFF),
      extraDetailLabel: 'Branch / SWIFT',
      extraDetailValue: 'Makati Main · BOPIPHMM',
      isPlaceholder: true,
    ),
  ];

  static LocalDonationChannel byId(LocalDonationChannelId id) {
    return channels.firstWhere((c) => c.id == id);
  }

  /// Parses and validates a PHP amount string with a strict ₱1.00 minimum.
  static PhpAmountValidation validatePhpInput(String rawInput) {
    final cleaned = rawInput.replaceAll('₱', '').replaceAll(',', '').trim();
    if (cleaned.isEmpty) {
      return const PhpAmountValidation(
        isValid: false,
        errorMessage: 'Enter an amount of at least ₱1.',
      );
    }
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite) {
      return const PhpAmountValidation(
        isValid: false,
        errorMessage: 'Enter a valid number in Philippine Pesos (₱).',
      );
    }
    if (parsed < minPhpAmount) {
      return const PhpAmountValidation(
        isValid: false,
        errorMessage: 'Minimum direct donation is ₱1.',
      );
    }
    if (parsed > maxPhpAmount) {
      return const PhpAmountValidation(
        isValid: false,
        errorMessage: 'Amount exceeds the ₱500,000 single-transfer limit.',
      );
    }
    final rounded = (parsed * 100).round() / 100.0;
    return PhpAmountValidation(isValid: true, amount: rounded);
  }

  static String formatPhp(double amount) {
    final safe = amount.isFinite ? amount.clamp(minPhpAmount, maxPhpAmount) : minPhpAmount;
    final isWhole = (safe - safe.roundToDouble()).abs() < 0.005;
    if (isWhole) {
      return '₱${_formatWithCommas(safe.round())}';
    }
    final whole = safe.truncate();
    final decimals = ((safe - whole) * 100).round().toString().padLeft(2, '0');
    return '₱${_formatWithCommas(whole)}.$decimals';
  }

  static String _formatWithCommas(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}

/// Renders a crisp, deterministic placeholder 25x25 QR-style matrix with
/// authentic finder squares, alignment square, timing bands, and seeded data
/// modules. Intended for visual placeholder display until real QR Ph assets
/// are supplied.
class DeterministicSampleQrCode extends StatelessWidget {
  const DeterministicSampleQrCode({
    required this.seed,
    required this.iconSvgAsset,
    required this.accentColor,
    super.key,
    this.size = 164,
  });

  final String seed;
  final String iconSvgAsset;
  final Color accentColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentColor.withAlpha(110),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(24),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _DeterministicQrPainter(
                seed: seed,
                foreground: const Color(0xFF0D0C22),
              ),
            ),
          ),
          Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(11),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(20),
                  blurRadius: 6,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: buildInlineOrAssetSvg(
              iconSvgAsset,
              key: const Key('php_qr_center_svg'),
              size: 32,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeterministicQrPainter extends CustomPainter {
  const _DeterministicQrPainter({
    required this.seed,
    required this.foreground,
  });

  static const int _gridSize = 25;

  final String seed;
  final Color foreground;

  int _fnv1aHash(String input) {
    var hash = 0x811c9dc5;
    for (var i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  bool _isInFinderZone(int r, int c) {
    final topLeft = r < 8 && c < 8;
    final topRight = r < 8 && c >= _gridSize - 8;
    final bottomLeft = r >= _gridSize - 8 && c < 8;
    return topLeft || topRight || bottomLeft;
  }

  bool _isInCenterBadgeZone(int r, int c) {
    return r >= 9 && r <= 15 && c >= 9 && c <= 15;
  }

  bool _isInAlignmentZone(int r, int c) {
    return r >= 16 && r <= 20 && c >= 16 && c <= 20;
  }

  void _drawFinder(
    Canvas canvas,
    Paint paint,
    double cell,
    int rowOffset,
    int colOffset,
  ) {
    for (var r = 0; r < 7; r++) {
      for (var c = 0; c < 7; c++) {
        final isOuter = r == 0 || r == 6 || c == 0 || c == 6;
        final isInner = r >= 2 && r <= 4 && c >= 2 && c <= 4;
        if (isOuter || isInner) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                (colOffset + c) * cell,
                (rowOffset + r) * cell,
                cell + 0.15,
                cell + 0.15,
              ),
              Radius.circular(cell * 0.18),
            ),
            paint,
          );
        }
      }
    }
  }

  void _drawAlignment(Canvas canvas, Paint paint, double cell) {
    const start = 16;
    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 5; c++) {
        final isBorder = r == 0 || r == 4 || c == 0 || c == 4;
        final isCenter = r == 2 && c == 2;
        if (isBorder || isCenter) {
          canvas.drawRect(
            Rect.fromLTWH(
              (start + c) * cell,
              (start + r) * cell,
              cell + 0.15,
              cell + 0.15,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / _gridSize;
    final paint = Paint()
      ..color = foreground
      ..style = PaintingStyle.fill;

    _drawFinder(canvas, paint, cell, 0, 0);
    _drawFinder(canvas, paint, cell, 0, _gridSize - 7);
    _drawFinder(canvas, paint, cell, _gridSize - 7, 0);
    _drawAlignment(canvas, paint, cell);

    var state = _fnv1aHash(seed);
    if (state == 0) state = 0x51a7f31;

    for (var r = 0; r < _gridSize; r++) {
      for (var c = 0; c < _gridSize; c++) {
        if (_isInFinderZone(r, c) ||
            _isInCenterBadgeZone(r, c) ||
            _isInAlignmentZone(r, c)) {
          continue;
        }

        // Authentic alternating timing patterns along row 6 and col 6
        if (r == 6 || c == 6) {
          if ((r + c).isEven) {
            canvas.drawRect(
              Rect.fromLTWH(c * cell, r * cell, cell + 0.15, cell + 0.15),
              paint,
            );
          }
          continue;
        }

        // Deterministic xorshift step per module for crisp random-like QR density
        state ^= (state << 13) & 0x7fffffff;
        state ^= (state >> 17) & 0x7fffffff;
        state ^= (state << 5) & 0x7fffffff;
        final filled = ((state ^ (r * 31 + c * 17)) & 3) != 0 &&
            ((state >> 3) & 1) == 1;
        if (filled) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                c * cell + cell * 0.04,
                r * cell + cell * 0.04,
                cell * 0.92,
                cell * 0.92,
              ),
              Radius.circular(cell * 0.22),
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DeterministicQrPainter oldDelegate) {
    return oldDelegate.seed != seed || oldDelegate.foreground != foreground;
  }
}
