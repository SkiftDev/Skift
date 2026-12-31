import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/inline_svg_icons.dart';

/// The drawing animates inside a fixed slot so scrolling never shifts the text.
class SettingsMotionIcon extends StatefulWidget {
  const SettingsMotionIcon(
      {super.key,
      required this.asset,
      required this.still,
      required this.held,
      this.value,
      this.fallback});
  final String asset;
  final bool still, held;
  final bool? value;
  final IconData? fallback;

  @override
  State<SettingsMotionIcon> createState() => _SettingsMotionIconState();
}

class _SettingsMotionIconState extends State<SettingsMotionIcon>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 880));
  ScrollPosition? _position;
  bool _queued = false, _visible = false, _press = false;
  double _delay = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next != _position) {
      _position?.removeListener(_schedule);
      _position = next;
      next?.addListener(_schedule);
    }
    _schedule();
  }

  void _schedule() {
    if (_queued || widget.still) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted || widget.still) return;
      final box = context.findRenderObject() as RenderBox?;
      final viewport =
          Scrollable.maybeOf(context)?.context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return;
      final y = box
          .localToGlobal(box.size.center(Offset.zero), ancestor: viewport)
          .dy;
      // A standalone card has no scroll boundary, so reveal it immediately.
      final h = viewport?.size.height ?? 0;
      if (h > 0 && (y < -30 || y > h + 30)) _visible = false;
      if (!_visible && (h == 0 || (y >= 0 && y <= h))) {
        _visible = true;
        _press = false;
        _delay = h == 0 || (_position?.isScrollingNotifier.value ?? false)
            ? 0
            : (y / h) * .27;
        _motion.duration = const Duration(milliseconds: 960);
        _motion.forward(from: 0);
      }
    });
  }

  @override
  void didUpdateWidget(SettingsMotionIcon old) {
    super.didUpdateWidget(old);
    if (widget.still) {
      _motion.stop();
      _visible = true;
    } else if (old.still) {
      _motion.value = 1;
      _visible = true;
    } else if ((widget.held && !old.held) || widget.value != old.value) {
      _press = true;
      _motion.duration = const Duration(milliseconds: 550);
      _motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_schedule);
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final asset = widget.asset;
    final shape = switch (asset) {
      'assets/icons/jigg_appearance.svg' => _Shape.fan,
      'assets/icons/jigg_settings.svg' => _Shape.gear,
      'assets/icons/jigg_region_filter.svg' => _Shape.globe,
      kSettingsNavigationMenuIconAsset => _Shape.nav,
      kSettingsColorSchemeIconAsset => _Shape.colors,
      kSettingsPlayerAppearanceIconAsset => _Shape.record,
      kSettingsUiIconsIconAsset => _Shape.tiles,
      kSettingsAudioQualityIconAsset ||
      'assets/icons/jigg_stream.svg' ||
      'assets/icons/jigg_sound.svg' =>
        _Shape.wave,
      kSettingsSoundsMotionIconAsset ||
      'assets/icons/jigg_motion.svg' =>
        _Shape.arch,
      _ => null,
    };
    final (glyph, tint) = switch (asset) {
      kSettingsPlaybackIconAsset => (
          Icons.play_circle_fill_rounded,
          0xffaa91ff
        ),
      kSettingsStorageIconAsset || 'assets/icons/jigg_offline.svg' => (
          Icons.offline_pin_rounded,
          0xff48d4af
        ),
      kSettingsAppFontIconAsset => (Icons.font_download_rounded, 0xffb094ff),
      kSettingsFontSizeIconAsset => (Icons.format_size_rounded, 0xff62d4ff),
      kSettingsUiStyleIconAsset => (Icons.style_rounded, 0xffffa96b),
      kSettingsSearchGenreCardsIconAsset => (
          Icons.manage_search_rounded,
          0xff4fd1c5
        ),
      kSettingsLibraryMoodsIconAsset => (
          Icons.auto_awesome_mosaic_rounded,
          0xffc084fc
        ),
      kSettingsProviderExtensionsIconAsset => (
          Icons.extension_rounded,
          0xff6ab6ff
        ),
      'assets/icons/jigg_timer.svg' => (Icons.timelapse_rounded, 0xffa990ff),
      'assets/icons/jigg_heart.svg' => (Icons.favorite_rounded, 0xffff649d),
      'assets/icons/jigg_video.svg' => (
          Icons.smart_display_rounded,
          0xffff8394
        ),
      'assets/icons/jigg_about.svg' => (Icons.info_rounded, 0xff66bbff),
      kBuyMeACoffeeIconAsset => (Icons.coffee_rounded, 0xffffb459),
      _ => (widget.fallback ?? Icons.widgets_rounded, 0xff66cebe)
    };
    final color = Color(tint);
    final child = shape != null
        ? null
        : asset.startsWith('assets/icons/integration_')
            ? buildInlineOrAssetSvg(asset, size: 30)
            : ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (rect) => LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.lerp(color, Colors.white, dark ? .45 : .08)!,
                          Color.lerp(color, Colors.black, dark ? .08 : .42)!
                        ]).createShader(rect),
                child: Icon(glyph, size: 35, color: Colors.white));
    return ExcludeSemantics(
        child: RepaintBoundary(
            child: SizedBox.square(
                dimension: 40,
                child: AnimatedBuilder(
                  animation: _motion,
                  child: child,
                  builder: (_, child) {
                    final time = widget.still ? 1.0 : _motion.value;
                    final phase =
                        _press ? time : Interval(_delay, 1).transform(time);
                    final pulse = _press
                        ? math.sin(phase * math.pi) *
                            math.pow(1 - phase, 1.4) *
                            2.0
                        : 0.0;
                    final t = _press
                        ? 1 - .42 * pulse
                        : Curves.easeOutBack.transform(phase);
                    return Transform.scale(
                        scale: _press ? 1 - .16 * pulse : .3 + .7 * t,
                        child: Transform.rotate(
                            angle: (_press ? pulse : t - 1) * .35,
                            child: shape == null
                                ? Center(child: child)
                                : CustomPaint(painter: _Mark(shape, t, dark))));
                  },
                ))));
  }
}

enum _Shape { fan, gear, globe, nav, colors, record, tiles, wave, arch }

class _Mark extends CustomPainter {
  const _Mark(this.shape, this.t, this.dark);
  final _Shape shape;
  final double t;
  final bool dark;

  Paint gradient(int a, int b) {
    Color tone(int c) =>
        dark ? Color(c) : Color.lerp(Color(c), Colors.black, .19)!;
    return Paint()
      ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [tone(a), tone(b)])
          .createShader(const Rect.fromLTWH(-16, -16, 32, 32));
  }

  @override
  void paint(Canvas c, Size s) {
    c.translate(s.width / 2, s.height / 2);
    c.scale(s.width / 40);
    final ice = gradient(0xff95ecff, 0xff6593ff);
    final rose = gradient(0xffffcf89, 0xffff679c);
    final lilac = gradient(0xffeed1ff, 0xff9075ff);
    final sea = gradient(0xffaffbea, 0xff21b9ab);
    void pill(double x, double y, double w, double h, Paint p,
        [double r = 20]) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, y), width: w, height: h),
              Radius.circular(r)),
          p);
    }

    void ring(double radius, double inner, Paint p) {
      c.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addOval(Rect.fromCircle(center: Offset.zero, radius: radius))
            ..addOval(Rect.fromCircle(center: Offset.zero, radius: inner)),
          p);
    }

    switch (shape) {
      case _Shape.fan:
        c.translate(-7 * t, 8 * t);
        for (int i = 0; i < 4; i++) {
          c.save();
          c.rotate((1.79 - .67 * i) * t);
          pill(0, -9 * t, 11, 11 + 18 * t, [ice, sea, rose, lilac][i], 4);
          c.restore();
        }
        c.drawCircle(Offset.zero, 2.1, Paint()..color = Colors.white);
      case _Shape.gear:
        c.rotate((t - 1) * 1.85);
        final p = gradient(0xffffc999, 0xfff36d9e);
        for (int i = 0; i < 8; i++) {
          pill(0, -10 - 4 * t, 7, 3 + 6 * t, p, 2.4);
          c.rotate(math.pi / 4);
        }
        ring(14, 2 + 4 * t, p);
      case _Shape.globe:
        c.rotate(-.37 * t);
        ice
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.7;
        c.drawCircle(Offset.zero, 15, ice);
        c.drawOval(
            Rect.fromCenter(
                center: Offset.zero, width: 29 - 16 * t, height: 30),
            ice);
        c.drawLine(Offset(-15 * t, 0), Offset(15 * t, 0), ice);
        c.drawCircle(Offset(14 * t, -4), 4.5, rose);
      case _Shape.nav:
        for (int i = -1; i <= 1; i++) {
          pill(i == 0 ? -6 * t : 0, i * 11 * t, i == 0 ? 21 : 33, 7,
              i == 0 ? sea : ice);
        }
        c.drawCircle(Offset(13 * t, 0), 3.5, lilac);
      case _Shape.colors:
        for (int i = 0; i < 3; i++) {
          final a = i * 2 * math.pi / 3 - .5 * math.pi;
          c.drawCircle(
              Offset.fromDirection(a, 8.6 * t), 10, [rose, ice, lilac][i]);
        }
      case _Shape.record:
        c.rotate(4 * t);
        ring(17, 4, lilac);
        c.drawArc(
            const Rect.fromLTWH(-12, -12, 24, 24),
            0,
            1.5,
            false,
            Paint()
              ..color = Colors.white70
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 2);
        c.drawCircle(Offset.zero, 2.5, rose);
      case _Shape.tiles:
        for (int i = 0; i < 4; i++) {
          pill((i.isEven ? -9 : 9) * t, (i < 2 ? -9 : 9) * t, 15, 15,
              [ice, lilac, rose, sea][i], i == 1 || i == 2 ? 8 : 4);
        }
      case _Shape.wave:
        for (int i = 0; i < 5; i++) {
          pill((i - 2) * 7 * t, 0, 5, 6 + [6, 20, 27, 13, 5][i] * t, sea);
        }
      case _Shape.arch:
        final path = Path()
          ..moveTo(-12, 10)
          ..lineTo(-12, 0)
          ..arcTo(
              const Rect.fromLTWH(-12, -12, 24, 24), math.pi, math.pi, false)
          ..lineTo(12, 10);
        final metric = path.computeMetrics().first;
        final p = gradient(0xffe6b6ff, 0xff42cee9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11
          ..strokeCap = StrokeCap.round;
        c.drawPath(metric.extractPath(0, metric.length * t.clamp(.01, 1.0)), p);
    }
  }

  @override
  bool shouldRepaint(_Mark old) =>
      old.shape != shape || old.t != t || old.dark != dark;
}
