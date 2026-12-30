import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import 'tyfs_icons.dart';

/// Borderless dual-tone offline cloud + slashed signal SVG icon.
const String _kOfflineSvgIcon = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <path d="M14.5 34.5h19.2a7.3 7.3 0 0 0 1.4-14.46A11.2 11.2 0 0 0 13.7 16.6a8.8 8.8 0 0 0 .8 17.9Z" fill="#FFFFFF" fill-opacity="0.14"/>
  <path d="M12.2 17.2A8.8 8.8 0 0 0 14.5 34.5h15.2" stroke="#FFFFFF" stroke-width="2.7" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M18.6 12.1A11.2 11.2 0 0 1 35.1 20.04a7.3 7.3 0 0 1 2.9 13.3" stroke="#FFFFFF" stroke-width="2.7" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M9.5 9.5 38.5 38.5" stroke="#FFFFFF" stroke-width="2.8" stroke-linecap="round"/>
</svg>''';

/// Clean offline state card shown whenever online catalogs (YouTube Music,
/// SoundCloud, Live Radio) cannot be reached. Offers a Retry action and an
/// optional shortcut straight into the Local Music Library.
class SkiftOfflineView extends StatelessWidget {
  const SkiftOfflineView({
    super.key,
    this.title = 'You\'re offline',
    this.message =
        'Connect to the internet to load online music catalogs, or play tracks from your Local Music Library.',
    this.onRetry,
    this.onOpenLocalLibrary,
    this.compact = false,
    this.isRetrying = false,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenLocalLibrary;
  final bool compact;
  final bool isRetrying;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Container(
      key: const Key('skift_offline_view'),
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 18 : 24),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.string(
            _kOfflineSvgIcon,
            key: const Key('skift_offline_svg_icon'),
            width: compact ? 42 : 52,
            height: compact ? 42 : 52,
            colorFilter: const ColorFilter.mode(
              SkiftPalette.coralRed,
              BlendMode.srcIn,
            ),
          ),
          SizedBox(height: compact ? 10 : 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: (compact
                    ? context.text.titleLarge
                    : context.text.headlineSmall)
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: tokens.inkMuted,
              height: 1.45,
            ),
          ),
          if (onRetry != null || onOpenLocalLibrary != null) ...[
            SizedBox(height: compact ? 16 : 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (onRetry != null)
                  Semantics(
                    button: true,
                    label: isRetrying ? 'Retrying' : 'Try again',
                    child: GestureDetector(
                      key: const Key('offline_retry_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: isRetrying
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onRetry!();
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.pureControl,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isRetrying)
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: tokens.onPureControl,
                                ),
                              )
                            else
                              TyfsIcon(
                                TyfsIconGlyph.refresh,
                                size: 15,
                                color: tokens.onPureControl,
                                strokeWidth: 1.9,
                              ),
                            const SizedBox(width: 8),
                            Text(
                              isRetrying ? 'Retrying...' : 'Try again',
                              style: context.text.bodySmall?.copyWith(
                                color: tokens.onPureControl,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (onOpenLocalLibrary != null)
                  GestureDetector(
                    key: const Key('offline_open_local_button'),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onOpenLocalLibrary!();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfaceHigh,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: tokens.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TyfsIcon(
                            TyfsIconGlyph.folderMusic,
                            size: 15,
                            color: tokens.ink,
                            strokeWidth: 1.75,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Local Library',
                            style: context.text.bodySmall?.copyWith(
                              color: tokens.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
