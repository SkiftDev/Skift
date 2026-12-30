import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'inline_svg_icons.dart';

/// Pure-Dart ISO/IEC 18004 QR Code encoder (Byte mode, Error Correction Level H
/// 30% recovery, Versions 1..12) ported from `.skift_web-reference-only/assets/js/qr-auth.js`.
///
/// High 30% Reed-Solomon error correction allows rendering a clean center Skift
/// badge while staying 100% scannable by standard phone cameras.
class SkiftQrMatrix {
  const SkiftQrMatrix({
    required this.size,
    required this.modules,
  });

  final int size;
  final List<Uint8List> modules;

  bool isDark(int row, int col) => modules[row][col] == 1;

  static SkiftQrMatrix encode(String text) => _QrEncoderH.encode(text);
}

class _QrVersionSpec {
  const _QrVersionSpec({
    required this.ecPerBlock,
    required this.blocks,
    required this.align,
  });

  final int ecPerBlock;
  final List<int> blocks; // pairs: [count, dataLen, ...]
  final List<int> align;
}

class _QrEncoderH {
  static const List<_QrVersionSpec?> _versions = <_QrVersionSpec?>[
    null,
    _QrVersionSpec(ecPerBlock: 17, blocks: [1, 9], align: []),
    _QrVersionSpec(ecPerBlock: 28, blocks: [1, 16], align: [6, 18]),
    _QrVersionSpec(ecPerBlock: 22, blocks: [2, 13], align: [6, 22]),
    _QrVersionSpec(ecPerBlock: 16, blocks: [4, 9], align: [6, 26]),
    _QrVersionSpec(ecPerBlock: 22, blocks: [2, 11, 2, 12], align: [6, 30]),
    _QrVersionSpec(ecPerBlock: 28, blocks: [4, 15], align: [6, 34]),
    _QrVersionSpec(ecPerBlock: 26, blocks: [4, 13, 1, 14], align: [6, 22, 38]),
    _QrVersionSpec(ecPerBlock: 26, blocks: [4, 14, 2, 15], align: [6, 24, 42]),
    _QrVersionSpec(ecPerBlock: 24, blocks: [4, 12, 4, 13], align: [6, 26, 46]),
    _QrVersionSpec(ecPerBlock: 28, blocks: [6, 15, 2, 16], align: [6, 28, 50]),
    _QrVersionSpec(ecPerBlock: 24, blocks: [3, 12, 8, 13], align: [6, 30, 54]),
    _QrVersionSpec(ecPerBlock: 28, blocks: [7, 14, 4, 15], align: [6, 32, 58]),
  ];

  static final Uint8List _gfExp = _buildGfExp();
  static final Uint8List _gfLog = _buildGfLog(_gfExp);

  static Uint8List _buildGfExp() {
    final exp = Uint8List(512);
    var x = 1;
    for (var i = 0; i < 255; i++) {
      exp[i] = x;
      x <<= 1;
      if ((x & 0x100) != 0) x ^= 0x11d;
    }
    for (var j = 255; j < 512; j++) {
      exp[j] = exp[j - 255];
    }
    return exp;
  }

  static Uint8List _buildGfLog(Uint8List exp) {
    final log = Uint8List(256);
    for (var i = 0; i < 255; i++) {
      log[exp[i]] = i;
    }
    return log;
  }

  static int _gfMul(int a, int b) {
    if (a == 0 || b == 0) return 0;
    return _gfExp[_gfLog[a] + _gfLog[b]];
  }

  static List<int> _rsGeneratorPoly(int degree) {
    var poly = <int>[1];
    for (var i = 0; i < degree; i++) {
      final next = List<int>.filled(poly.length + 1, 0);
      final root = _gfExp[i];
      for (var j = 0; j < poly.length; j++) {
        next[j] ^= poly[j];
        next[j + 1] ^= _gfMul(poly[j], root);
      }
      poly = next;
    }
    return poly;
  }

  static List<int> _rsComputeRemainder(List<int> data, int ecLen) {
    final gen = _rsGeneratorPoly(ecLen);
    final rem = List<int>.filled(ecLen, 0);
    for (final byte in data) {
      final factor = byte ^ rem[0];
      for (var k = 0; k < ecLen - 1; k++) {
        rem[k] = rem[k + 1];
      }
      rem[ecLen - 1] = 0;
      if (factor != 0) {
        for (var j = 0; j < ecLen; j++) {
          rem[j] ^= _gfMul(gen[j + 1], factor);
        }
      }
    }
    return rem;
  }

  static SkiftQrMatrix encode(String text) {
    final bytes = utf8.encode(text);
    var ver = 1;
    while (ver <= 12) {
      final spec = _versions[ver]!;
      var dataCap = 0;
      for (var b = 0; b < spec.blocks.length; b += 2) {
        dataCap += spec.blocks[b] * spec.blocks[b + 1];
      }
      final lenBits = ver <= 9 ? 8 : 16;
      final maxBytes = (dataCap * 8 - 4 - lenBits) ~/ 8;
      if (bytes.length <= maxBytes) break;
      ver++;
    }
    if (ver > 12) {
      throw ArgumentError('QR payload exceeds supported Version 12 EC-H limit.');
    }

    final spec = _versions[ver]!;
    var totalDataBytes = 0;
    for (var k = 0; k < spec.blocks.length; k += 2) {
      totalDataBytes += spec.blocks[k] * spec.blocks[k + 1];
    }

    final bitBuf = <int>[];
    void pushBits(int val, int count) {
      for (var i = count - 1; i >= 0; i--) {
        bitBuf.add((val >>> i) & 1);
      }
    }

    pushBits(0x4, 4); // Byte mode
    pushBits(bytes.length, ver <= 9 ? 8 : 16);
    for (final b in bytes) {
      pushBits(b, 8);
    }

    final maxDataBits = totalDataBytes * 8;
    final term = math.min(4, maxDataBits - bitBuf.length);
    pushBits(0, term);
    while (bitBuf.length % 8 != 0) {
      bitBuf.add(0);
    }

    final dataCodewords = <int>[];
    for (var ci = 0; ci < bitBuf.length; ci += 8) {
      var val = 0;
      for (var bj = 0; bj < 8; bj++) {
        val = (val << 1) | bitBuf[ci + bj];
      }
      dataCodewords.add(val);
    }
    var padToggle = 0;
    while (dataCodewords.length < totalDataBytes) {
      dataCodewords.add(padToggle == 1 ? 0x11 : 0xec);
      padToggle ^= 1;
    }

    final dataBlocks = <List<int>>[];
    final ecBlocks = <List<int>>[];
    var offset = 0;
    var maxBlockLen = 0;
    for (var g = 0; g < spec.blocks.length; g += 2) {
      final countB = spec.blocks[g];
      final lenB = spec.blocks[g + 1];
      if (lenB > maxBlockLen) maxBlockLen = lenB;
      for (var n = 0; n < countB; n++) {
        final slice = dataCodewords.sublist(offset, offset + lenB);
        offset += lenB;
        dataBlocks.add(slice);
        ecBlocks.add(_rsComputeRemainder(slice, spec.ecPerBlock));
      }
    }

    final finalCodewords = <int>[];
    for (var col = 0; col < maxBlockLen; col++) {
      for (final db in dataBlocks) {
        if (col < db.length) finalCodewords.add(db[col]);
      }
    }
    for (var ecol = 0; ecol < spec.ecPerBlock; ecol++) {
      for (final eb in ecBlocks) {
        finalCodewords.add(eb[ecol]);
      }
    }

    final size = ver * 4 + 17;
    final modules = List<Uint8List>.generate(size, (_) => Uint8List(size));
    final isFunc = List<Uint8List>.generate(size, (_) => Uint8List(size));

    void setFuncModule(int row, int col, bool dark) {
      if (row < 0 || row >= size || col < 0 || col >= size) return;
      modules[row][col] = dark ? 1 : 0;
      isFunc[row][col] = 1;
    }

    void drawFinder(int topR, int leftC) {
      for (var dy = -1; dy <= 7; dy++) {
        for (var dx = -1; dx <= 7; dx++) {
          final dist = math.max((dx - 3).abs(), (dy - 3).abs());
          final dark =
              dx >= 0 && dx <= 6 && dy >= 0 && dy <= 6 && (dist == 3 || dist <= 1);
          setFuncModule(topR + dy, leftC + dx, dark);
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, size - 7);
    drawFinder(size - 7, 0);

    for (var ti = 8; ti < size - 8; ti++) {
      setFuncModule(6, ti, ti.isEven);
      setFuncModule(ti, 6, ti.isEven);
    }

    final al = spec.align;
    for (var ai = 0; ai < al.length; ai++) {
      for (var aj = 0; aj < al.length; aj++) {
        if ((ai == 0 && aj == 0) ||
            (ai == 0 && aj == al.length - 1) ||
            (ai == al.length - 1 && aj == 0)) {
          continue;
        }
        final ar = al[ai];
        final ac = al[aj];
        for (var ady = -2; ady <= 2; ady++) {
          for (var adx = -2; adx <= 2; adx++) {
            final ad = math.max(adx.abs(), ady.abs());
            setFuncModule(ar + ady, ac + adx, ad != 1);
          }
        }
      }
    }

    for (var fi = 0; fi <= 8; fi++) {
      if (fi != 6) {
        if (isFunc[8][fi] == 0) setFuncModule(8, fi, false);
        if (isFunc[fi][8] == 0) setFuncModule(fi, 8, false);
      }
    }
    for (var fj = 0; fj < 8; fj++) {
      if (isFunc[8][size - 1 - fj] == 0) {
        setFuncModule(8, size - 1 - fj, false);
      }
      if (fj < 7 && isFunc[size - 1 - fj][8] == 0) {
        setFuncModule(size - 1 - fj, 8, false);
      }
    }
    setFuncModule(size - 8, 8, true);

    if (ver >= 7) {
      var vRem = ver << 12;
      for (var vi = 17; vi >= 12; vi--) {
        if ((vRem & (1 << vi)) != 0) vRem ^= 0x1f25 << (vi - 12);
      }
      final vBits = (ver << 12) | vRem;
      for (var vb = 0; vb < 18; vb++) {
        final vDark = ((vBits >>> vb) & 1) == 1;
        final va = size - 11 + (vb % 3);
        final vc = vb ~/ 3;
        setFuncModule(vc, va, vDark);
        setFuncModule(va, vc, vDark);
      }
    }

    final allBits = <int>[];
    for (final cw in finalCodewords) {
      for (var fb = 7; fb >= 0; fb--) {
        allBits.add((cw >>> fb) & 1);
      }
    }

    var bitIdx = 0;
    var upward = true;
    for (var rightCol = size - 1; rightCol >= 1; rightCol -= 2) {
      if (rightCol == 6) rightCol = 5;
      for (var step = 0; step < size; step++) {
        final rr = upward ? (size - 1 - step) : step;
        for (var dc = 0; dc < 2; dc++) {
          final cc = rightCol - dc;
          if (isFunc[rr][cc] == 0) {
            modules[rr][cc] = bitIdx < allBits.length ? allBits[bitIdx++] : 0;
          }
        }
      }
      upward = !upward;
    }

    void writeFormatBits(List<Uint8List> grid, int mask) {
      final data = (0x02 << 3) | mask; // EC Level H = 10
      var rem = data << 10;
      for (var i = 14; i >= 10; i--) {
        if ((rem & (1 << i)) != 0) rem ^= 0x537 << (i - 10);
      }
      final bits = ((data << 10) | rem) ^ 0x5412;

      const tlRowCols = [0, 1, 2, 3, 4, 5, 7, 8];
      for (var a = 0; a < 8; a++) {
        grid[8][tlRowCols[a]] = (bits >>> (14 - a)) & 1;
      }
      const tlColRows = [7, 5, 4, 3, 2, 1, 0];
      for (var b2 = 0; b2 < 7; b2++) {
        grid[tlColRows[b2]][8] = (bits >>> (6 - b2)) & 1;
      }
      for (var c2 = 0; c2 < 7; c2++) {
        grid[size - 1 - c2][8] = (bits >>> (14 - c2)) & 1;
      }
      for (var d2 = 0; d2 < 8; d2++) {
        grid[8][size - 8 + d2] = (bits >>> (7 - d2)) & 1;
      }
      grid[size - 8][8] = 1;
    }

    bool maskCond(int mask, int r, int c) {
      return switch (mask) {
        0 => (r + c) % 2 == 0,
        1 => r % 2 == 0,
        2 => c % 3 == 0,
        3 => (r + c) % 3 == 0,
        4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
        5 => ((r * c) % 2) + ((r * c) % 3) == 0,
        6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
        _ => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
      };
    }

    int scoreGrid(List<Uint8List> grid) {
      var penalty = 0;
      for (var r = 0; r < size; r++) {
        var runVal = grid[r][0];
        var runLen = 1;
        for (var c = 1; c < size; c++) {
          if (grid[r][c] == runVal) {
            runLen++;
          } else {
            if (runLen >= 5) penalty += 3 + (runLen - 5);
            runVal = grid[r][c];
            runLen = 1;
          }
        }
        if (runLen >= 5) penalty += 3 + (runLen - 5);
      }
      for (var c = 0; c < size; c++) {
        var runVal = grid[0][c];
        var runLen = 1;
        for (var r = 1; r < size; r++) {
          if (grid[r][c] == runVal) {
            runLen++;
          } else {
            if (runLen >= 5) penalty += 3 + (runLen - 5);
            runVal = grid[r][c];
            runLen = 1;
          }
        }
        if (runLen >= 5) penalty += 3 + (runLen - 5);
      }
      for (var r = 0; r < size - 1; r++) {
        for (var c = 0; c < size - 1; c++) {
          final v = grid[r][c];
          if (v == grid[r][c + 1] &&
              v == grid[r + 1][c] &&
              v == grid[r + 1][c + 1]) {
            penalty += 3;
          }
        }
      }
      return penalty;
    }

    List<Uint8List>? bestGrid;
    var bestScore = 1 << 30;
    for (var m = 0; m < 8; m++) {
      final candidate = List<Uint8List>.generate(size, (r) {
        final rowArr = Uint8List.fromList(modules[r]);
        for (var c = 0; c < size; c++) {
          if (isFunc[r][c] == 0 && maskCond(m, r, c)) {
            rowArr[c] ^= 1;
          }
        }
        return rowArr;
      });
      writeFormatBits(candidate, m);
      final sc = scoreGrid(candidate);
      if (sc < bestScore) {
        bestScore = sc;
        bestGrid = candidate;
      }
    }

    return SkiftQrMatrix(size: size, modules: bestGrid!);
  }
}

/// Renders a high-contrast rounded ISO/IEC 18004 QR code with an optional
/// centered monogram badge matching Skift Web's QR styling.
class SkiftQrCodeView extends StatelessWidget {
  const SkiftQrCodeView({
    super.key,
    required this.data,
    this.size = 196,
    this.foregroundColor = const Color(0xFF14111B),
    this.backgroundColor = Colors.white,
    this.accentColor = const Color(0xFFDDB7F9),
    this.showCenterBadge = true,
  });

  final String data;
  final double size;
  final Color foregroundColor;
  final Color backgroundColor;
  final Color accentColor;
  final bool showCenterBadge;

  @override
  Widget build(BuildContext context) {
    final matrix = SkiftQrMatrix.encode(data);
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(45),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size - 24),
            painter: _QrMatrixPainter(
              matrix: matrix,
              foregroundColor: foregroundColor,
              clearCenter: showCenterBadge,
            ),
          ),
          if (showCenterBadge)
            Container(
              key: const Key('qr_center_app_icon_badge'),
              width: size * 0.22,
              height: size * 0.22,
              padding: EdgeInsets.all(size * 0.022),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF161616),
                    Color(0xFF0A0A0A),
                  ],
                ),
                borderRadius: BorderRadius.circular(size * 0.06),
                border: Border.all(color: backgroundColor, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0A0A0A).withAlpha(64),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: buildInlineOrAssetSvg(
                  kSkiftLogoMarkAsset,
                  key: const Key('qr_center_skift_logo_svg'),
                  size: size * 0.145,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  const _QrMatrixPainter({
    required this.matrix,
    required this.foregroundColor,
    required this.clearCenter,
  });

  final SkiftQrMatrix matrix;
  final Color foregroundColor;
  final bool clearCenter;

  @override
  void paint(Canvas canvas, Size size) {
    final n = matrix.size;
    final cell = size.width / n;
    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final center = (n - 1) * 0.5;
    final cutHalf = math.max(3.6, n * 0.13);

    bool isFinderZone(int r, int c) =>
        (r < 7 && c < 7) || (r < 7 && c >= n - 7) || (r >= n - 7 && c < 7);

    bool isCenterCutout(int r, int c) {
      if (!clearCenter) return false;
      return (c - center).abs() <= cutHalf && (r - center).abs() <= cutHalf;
    }

    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (!matrix.isDark(r, c) || isCenterCutout(r, c)) continue;
        final rect = Rect.fromLTWH(c * cell, r * cell, cell, cell);
        if (isFinderZone(r, c)) {
          canvas.drawRect(rect.inflate(0.25), paint);
        } else {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              rect.deflate(cell * 0.06),
              Radius.circular(cell * 0.28),
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) =>
      oldDelegate.matrix != matrix ||
      oldDelegate.foregroundColor != foregroundColor ||
      oldDelegate.clearCenter != clearCenter;
}
