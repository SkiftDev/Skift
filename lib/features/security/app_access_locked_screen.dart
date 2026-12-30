import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/skift_providers.dart';
import '../../core/security/app_access_service.dart';
import '../../core/theme/skift_theme.dart';
import '../auth/auth_screen.dart';

/// Minimal full-screen gate shown briefly during initial beta access check
/// when no valid cached lease is present yet.
class AppAccessCheckingScreen extends StatelessWidget {
  const AppAccessCheckingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: tokens.accent,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Verifying beta access...',
                style: context.text.bodyMedium?.copyWith(
                  color: tokens.inkMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Non-dismissible full-screen lock screen displayed whenever remote beta
/// access is disabled, expired, requires an update, requires sign-in, or the
/// 24-hour offline lease has expired.
class AppAccessLockedScreen extends ConsumerWidget {
  const AppAccessLockedScreen({
    required this.accessState,
    super.key,
  });

  final AppAccessState accessState;

  static const MethodChannel _shareChannel =
      MethodChannel('com.skift.app/share');

  /// Canonical vector recreation of `assets/illustrations/ghost_lantern.svg`
  /// mirrored inline so it renders immediately across Hot Reload / Hot Restart
  /// and offline builds without asset-bundle latency.
  static const String _kGhostLanternHeroSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="-36 0 436 440" fill="none">
  <defs>
    <radialGradient id="lanternGlowOuter" cx="67" cy="274" r="92" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFE066" stop-opacity="0.72"/>
      <stop offset="25%" stop-color="#FFA726" stop-opacity="0.44"/>
      <stop offset="55%" stop-color="#FF7043" stop-opacity="0.18"/>
      <stop offset="82%" stop-color="#FF6D00" stop-opacity="0.04"/>
      <stop offset="100%" stop-color="#FF6D00" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="lanternGlowCore" cx="67" cy="274" r="34" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFDE7" stop-opacity="0.95"/>
      <stop offset="45%" stop-color="#FFD54F" stop-opacity="0.78"/>
      <stop offset="100%" stop-color="#FF8F00" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="ghostBodyGrad" x1="90" y1="60" x2="310" y2="320" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#ECEDF0"/>
      <stop offset="55%" stop-color="#E5E7EB"/>
      <stop offset="100%" stop-color="#DFE2E7"/>
    </linearGradient>
    <linearGradient id="ghostBellyGlow" x1="96" y1="190" x2="178" y2="295" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFF8E1" stop-opacity="0.82"/>
      <stop offset="55%" stop-color="#FFF3CD" stop-opacity="0.45"/>
      <stop offset="100%" stop-color="#E5E7EB" stop-opacity="0"/>
    </linearGradient>
    <linearGradient id="flameOuter" x1="67" y1="254" x2="67" y2="290" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FF3D00"/>
      <stop offset="52%" stop-color="#FF9100"/>
      <stop offset="100%" stop-color="#FFEE58"/>
    </linearGradient>
    <linearGradient id="flameInner" x1="67" y1="265" x2="67" y2="290" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="45%" stop-color="#FFF59D"/>
      <stop offset="100%" stop-color="#FFD600"/>
    </linearGradient>
  </defs>

  <g stroke="#292C31" stroke-width="6.5" stroke-linecap="round" stroke-linejoin="round">
    <rect x="228" y="302" width="32" height="19" rx="7" transform="rotate(34 244 311.5)" fill="none"/>
    <path d="M247 321L264 333" stroke="#363940" stroke-width="6.5"/>
    <rect x="255" y="328" width="33" height="20" rx="7" transform="rotate(34 271.5 338)" fill="none"/>
    <path d="M280 347L297 359" stroke="#363940" stroke-width="6.5"/>
    <rect x="288" y="354" width="34" height="20" rx="7" transform="rotate(30 305 364)" fill="none"/>
  </g>
  <g stroke="#4A4E57" stroke-width="1.4" stroke-linecap="round" opacity="0.7">
    <path d="M264 331L278 340"/>
    <path d="M297 357L312 365"/>
  </g>

  <path d="M126 286 C132 308 148 326 156 322 C164 318 158 292 162 276 C178 296 208 328 228 344 C240 353 246 350 248 338 C250 326 250 315 256 306 C262 297 272 288 282 292 C291 296 296 304 301 299 C305 294 301 274 297 254 C294 238 298 232 310 234 C328 237 352 246 357 236 C361 228 352 214 342 198 L268 184 L126 256 Z" fill="#4D4F54"/>

  <path d="M174 326 C181 334 191 341 198 345 C199 351 199 356 196 359 C193 356 190 351 187 351 C185 351 186 361 183 364 C178 364 172 346 174 326 Z" fill="#585B61" transform="translate(2, 2)"/>
  <path d="M174 326 C181 334 191 341 198 345 C199 351 199 356 196 359 C193 356 190 351 187 351 C185 351 186 361 183 364 C178 364 172 346 174 326 Z" fill="#F4F6F9"/>

  <path d="M322 245 C329 242 338 247 338 253 C338 257 328 257 323 254 C319 251 319 247 322 245 Z" fill="#585B61" transform="translate(1.5, 2)"/>
  <path d="M322 245 C329 242 338 247 338 253 C338 257 328 257 323 254 C319 251 319 247 322 245 Z" fill="#F4F6F9"/>

  <path d="M320 270 C325 266 331 271 339 272 C347 272 351 277 353 285 C350 285 344 277 340 278 C338 279 343 289 344 294 C338 295 330 284 326 279 C321 275 318 272 320 270 Z" fill="#585B61" transform="translate(2, 2)"/>
  <path d="M320 270 C325 266 331 271 339 272 C347 272 351 277 353 285 C350 285 344 277 340 278 C338 279 343 289 344 294 C338 295 330 284 326 279 C321 275 318 272 320 270 Z" fill="#F4F6F9"/>

  <ellipse cx="288" cy="310" rx="5.5" ry="8.5" transform="rotate(-24 288 310)" fill="#585B61" opacity="0.85"/>
  <ellipse cx="287" cy="309" rx="5.5" ry="8.5" transform="rotate(-24 287 309)" fill="#F4F6F9"/>
  <ellipse cx="335" cy="334" rx="5.5" ry="8.2" transform="rotate(-26 335 334)" fill="#585B61" opacity="0.85"/>
  <ellipse cx="334" cy="333" rx="5.5" ry="8.2" transform="rotate(-26 334 333)" fill="#F4F6F9"/>
  <ellipse cx="255" cy="369" rx="5.5" ry="8.5" transform="rotate(-26 255 369)" fill="#585B61" opacity="0.85"/>
  <ellipse cx="254" cy="368" rx="5.5" ry="8.5" transform="rotate(-26 254 368)" fill="#F4F6F9"/>

  <circle cx="67" cy="211" r="13.5" stroke="#2D3035" stroke-width="3.6" fill="none"/>

  <path d="M188 28 C136 32 106 60 98 106 C94 128 92 138 82 145 C64 156 52 172 53 190 C54 202 64 206 74 202 C83 198 87 183 94 180 C98 179 101 182 101 187 C99 224 109 274 124 298 C130 307 137 305 138 294 C140 278 144 263 148 262 C153 261 164 282 184 304 C199 321 212 332 221 335 C228 337 230 326 232 314 C234 302 246 297 250 286 C253 276 258 270 272 276 C284 281 292 287 294 277 C296 263 288 242 286 229 C285 219 294 216 308 219 C326 223 346 233 351 224 C355 217 344 202 335 184 C318 152 308 118 294 84 C276 42 238 24 188 28 Z" fill="url(#ghostBodyGrad)"/>

  <path d="M236 36 C264 52 282 82 295 118 C306 148 317 177 334 202 C338 209 346 218 345 223 C342 227 328 220 314 217 C304 215 296 215 292 219 C296 211 312 212 329 216 C333 217 334 213 331 207 C312 182 298 146 284 106 C272 72 256 48 236 36 Z" fill="#F5F5F0" fill-opacity="0.85"/>

  <path d="M104 166 C114 159 124 172 136 190 C148 208 156 220 153 232 C148 248 139 266 135 289 C134 297 129 298 124 292 C111 268 102 224 104 166 Z" fill="url(#ghostBellyGlow)"/>

  <path d="M58 190 C61 199 70 201 77 197" stroke="#575A60" stroke-width="1.6" stroke-linecap="round"/>
  <path d="M101 187 C101 174 103 164 107 159" stroke="#7A7D85" stroke-width="1.15" stroke-linecap="round" opacity="0.6"/>
  <path d="M185 147 C163 154 152 172 153 192 C154 204 164 208 175 204 C185 200 186 184 196 183 C200 183 202 185 204 187" stroke="#4F5258" stroke-width="2.0" stroke-linecap="round" stroke-linejoin="round" fill="none"/>

  <ellipse cx="133" cy="99" rx="9" ry="19.5" transform="rotate(9 133 99)" fill="#4D4E52"/>
  <ellipse cx="167" cy="105" rx="9" ry="19.5" transform="rotate(9 167 105)" fill="#4D4E52"/>
  <ellipse cx="140" cy="143" rx="5.8" ry="6.4" fill="#4D4E52"/>

  <circle cx="67" cy="274" r="92" fill="url(#lanternGlowOuter)"/>
  <circle cx="67" cy="274" r="34" fill="url(#lanternGlowCore)"/>

  <g>
    <circle cx="67" cy="224" r="3.4" fill="#2A2D32"/>
    <path d="M56 232 C58 226 62 224 67 224 C72 224 76 226 78 232 Z" fill="#2E3136"/>
    <rect x="54" y="231" width="26" height="3.2" rx="1.6" fill="#25282C"/>
    <path d="M56 234 L78 234 L84 247 L50 247 Z" fill="#32353B"/>
    <path d="M45 247 C45 245.5 47 245 49 245 L85 245 C87 245 89 245.5 89 247 L88 252 L46 252 Z" fill="#3A3E45"/>
    <path d="M48 252 L86 252 L79 291 L55 291 Z" fill="#FFD54F" fill-opacity="0.45"/>
    <path d="M67 289 C57 289 54 280 57 272 C58 269 60 267 61 264 C62.5 267 64 268 65 267 C65 262 63 257 64 254 C68.5 258 71.5 263 72.5 268 C73.5 266 75 264 76 262 C79 268 80 275 78 281 C76 286 72 289 67 289 Z" fill="url(#flameOuter)"/>
    <path d="M67 288 C61 288 59 282 61 276 C62 273 64 271 65.5 268 C66.5 271 68 272 69.5 269 C72 273 74.5 277 73.5 283 C72.5 286 70 288 67 288 Z" fill="url(#flameInner)"/>
    <path d="M67 288 C64 288 63 285 65 282 C66 280.5 67 280 67.5 280 C68.5 281.5 70 284 69.5 286.5 C69 287.6 68 288 67 288 Z" fill="#2676D9"/>
    <path d="M47 252 L55 291 M87 252 L79 291 M67 252 L67 291" stroke="#33363C" stroke-width="3.6" stroke-linecap="round"/>
    <path d="M47 252 L87 252" stroke="#2B2E33" stroke-width="3.2"/>
    <rect x="49" y="290" width="36" height="4" rx="2" fill="#32353B"/>
    <path d="M53 294 L81 294 C78 300 73 303 67 303 C61 303 56 300 53 294 Z" fill="#2A2D32"/>
  </g>
</svg>
''';

  Future<void> _openActionUrl(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;
    try {
      await _shareChannel.invokeMethod<bool>('openUrl', <String, dynamic>{
        'url': trimmed,
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final authState = ref.watch(authProvider);
    final isSignedIn = authState.isAuthenticated;
    final signedInEmail = authState.user?.email.trim() ?? '';
    final title = accessState.title.trim().isNotEmpty
        ? accessState.title.trim()
        : AppAccessService.defaultTitleFor(accessState.reason);
    final message = accessState.message.trim().isNotEmpty
        ? accessState.message.trim()
        : AppAccessService.defaultMessageFor(accessState.reason);
    final actionUrl = accessState.actionUrl.trim();
    final showSignInAction =
        accessState.reason == AppAccessReason.loginRequired && !isSignedIn;

    return PopScope(
      canPop: false,
      child: Scaffold(
        key: const Key('app_access_locked_screen'),
        backgroundColor: tokens.canvas,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      key: const Key('access_gate_hero_svg'),
                      width: 149,
                      height: 150,
                      child: SvgPicture.string(
                        _kGhostLanternHeroSvg,
                        width: 149,
                        height: 150,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: context.text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: tokens.ink,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium?.copyWith(
                        color: tokens.inkMuted,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        key: const Key('access_gate_retry_button'),
                        onPressed: accessState.isRefreshing
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(appAccessProvider.notifier)
                                    .refresh(
                                      showSpinner: true,
                                      forceNewRequest: true,
                                    );
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: tokens.accent,
                          foregroundColor: tokens.onAccent,
                          disabledBackgroundColor: tokens.accent,
                          disabledForegroundColor: tokens.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: accessState.isRefreshing
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: tokens.onAccent,
                                ),
                              )
                            : const Text(
                                'Try again',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                      ),
                    ),
                    if (actionUrl.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton(
                          key: const Key('access_gate_action_url_button'),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            _openActionUrl(actionUrl);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.ink,
                            side: BorderSide(color: tokens.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            accessState.reason == AppAccessReason.updateRequired
                                ? 'Get Latest Update'
                                : 'More Info',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (showSignInAction) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton(
                          key: const Key('access_gate_sign_in_button'),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            AuthScreen.show(
                              context,
                              initialMode: AuthMode.signIn,
                            );
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.ink,
                            side: BorderSide(color: tokens.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Sign In',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (isSignedIn &&
                        accessState.reason ==
                            AppAccessReason.loginRequired) ...[
                      const SizedBox(height: 16),
                      Text(
                        signedInEmail.isNotEmpty
                            ? 'Signed in as $signedInEmail'
                            : 'Signed in',
                        textAlign: TextAlign.center,
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.inkMuted,
                        ),
                      ),
                      TextButton(
                        key: const Key('access_gate_sign_out_button'),
                        onPressed: () async {
                          HapticFeedback.selectionClick();
                          await ref.read(authProvider.notifier).signOut();
                        },
                        child: Text(
                          'Switch account',
                          style: TextStyle(
                            color: tokens.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    if (accessState.deviceUid.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Text(
                        'Device ID: ${accessState.deviceUid}',
                        textAlign: TextAlign.center,
                        style: SkiftTheme.mono(
                          color: tokens.inkMuted.withAlpha(150),
                          size: 10,
                        ),
                      ),
                    ],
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
