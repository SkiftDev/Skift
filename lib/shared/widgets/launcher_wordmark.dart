import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/launcher_icon.dart';
import '../../core/theme/skift_theme.dart';

extension LauncherWordmark on LauncherIcon {
  double get wordmarkAspect => 2160 / 740;

  Widget wordmark(BuildContext context, {required Key key, double? width}) {
    return SvgPicture.asset(
      context.tokens.headerBannerAsset(Theme.of(context).brightness),
      key: key,
      semanticsLabel: 'Skift',
      width: width ?? 24 * wordmarkAspect,
      height: width == null ? 24 : width / wordmarkAspect,
    );
  }
}
