import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/theme/skift_theme.dart';
import 'auth_brand_artwork.dart';

/// Displays a consistent popup informing the user that Spotify account linking
/// is not yet available whenever they tap Spotify Connect (Library) or Spotify
/// Login (Auth screen).
Future<void> showSpotifyLinkingUnavailableDialog(
  BuildContext context, {
  VoidCallback? onImportByLink,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss Spotify linking notice',
    barrierColor: Colors.black.withAlpha(155),
    transitionDuration: const Duration(milliseconds: 190),
    pageBuilder: (dialogContext, _, __) {
      return _SpotifyLinkingUnavailableDialog(
        onImportByLink: onImportByLink == null
            ? null
            : () {
                Navigator.of(dialogContext).pop();
                onImportByLink();
              },
      );
    },
  );
}

class _SpotifyLinkingUnavailableDialog extends StatelessWidget {
  const _SpotifyLinkingUnavailableDialog({
    this.onImportByLink,
  });

  final VoidCallback? onImportByLink;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              key: const Key('spotify_linking_unavailable_dialog'),
              color: tokens.sheet,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: tokens.border),
              ),
              elevation: 20,
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: tokens.surfaceHigh,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: tokens.border),
                          ),
                          child: const Center(
                            child: SocialProviderGlyph(
                              provider: AuthProviderType.spotify,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Spotify Linking Unavailable',
                            style: context.text.titleMedium?.copyWith(
                              color: tokens.ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: tokens.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Spotify account linking is not yet available.',
                      style: context.text.bodyMedium?.copyWith(
                        color: tokens.ink,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      onImportByLink != null
                          ? 'You can still import public Spotify playlists by pasting a link, or import from Tidal, YouTube Music, Deezer, Apple Music & more without signing in.'
                          : 'Please sign in with Google, Facebook, or Email for now. You can still import public playlists by link in Library without linking a Spotify account.',
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (onImportByLink != null) ...[
                          Expanded(
                            child: GestureDetector(
                              key: const Key(
                                'spotify_unavailable_import_link_button',
                              ),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                onImportByLink!();
                              },
                              child: Container(
                                height: 38,
                                decoration: BoxDecoration(
                                  color: tokens.surfaceHigh,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: tokens.border),
                                ),
                                child: Center(
                                  child: Text(
                                    'Import by link',
                                    style: context.text.labelLarge?.copyWith(
                                      color: tokens.ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: GestureDetector(
                            key: const Key('spotify_unavailable_ok_button'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              Navigator.of(context).pop();
                            },
                            child: Container(
                              height: 38,
                              decoration: BoxDecoration(
                                color: tokens.isMinimal
                                    ? tokens.pureControl
                                    : tokens.accent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Text(
                                  'Got it',
                                  style: context.text.labelLarge?.copyWith(
                                    color: tokens.isMinimal
                                        ? tokens.onPureControl
                                        : tokens.onAccent,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
