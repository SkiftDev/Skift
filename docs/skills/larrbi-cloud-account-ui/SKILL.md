---
name: larrbi-cloud-account-ui
description: >-
  Design system and implementation skill for the Larrbi Cloud Account UI aesthetic
  in Flutter: Cloud identity hero cards, duotone SVG badges, primary + 3 quick-access
  squircle action rows, full-screen grouped settings hubs, bottom-sheet credential
  modals, and 3-step QR reticle flows. Use when building new account, cloud, security,
  settings, or modal screens in larrbi_app that should match the Cloud Account Settings
  and QR Device Login UI.
---

# Larrbi Cloud Account UI Skill

Use this skill whenever creating or restyling Flutter screens, cards, action bars, or modal flows in `larrbi_app` to match the Cloud Account & QR Device Login visual system.

## Design Language Summary

This UI combines calm obsidian/paper surfaces with soft lilac-pastel primary accents, crisp hairline borders, monospaced technical micro-labels, and `24x24` duotone SVGs. Every component reads theme colors from `context.tokens` (`LarrbiThemeTokens`) so it automatically adapts across **Obsidian Dark**, **AMOLED Dark**, **Paper Light**, and **Minimal Monochrome** modes.

### Core Visual Tokens

- **Surface ladder**: `tokens.canvas` (scaffold) → `tokens.surface` (cards/groups) → `tokens.surfaceHigh` (inputs, chips, quick buttons) → `tokens.sheet` (bottom sheets & dialogs).
- **Borders**: `Border.all(color: tokens.border)` everywhere on cards, chips, and circular buttons; accented highlights use `accent.withAlpha(70..110)`.
- **Tinted fills**: `accent.withAlpha(24..32)` for icon badges, status pills, and feedback banners.
- **Semantic accent roles**:
  - Primary / Cloud: `tokens.accent` (`LarrbiPalette.wordmarkLilac`)
  - Device / QR / Network: `LarrbiPalette.iceCyan`
  - Security / Password / Warning: `LarrbiPalette.sunnyYellow`
  - Cloud Storage / Secondary: `LarrbiPalette.electricViolet`
  - Destructive / Error: `LarrbiPalette.coralRed`
  - Verified / Ready: `Color(0xFF4ADE80)`
- **Typography pairing**:
  - Display & row titles: `context.text.titleLarge` / `titleSmall` (`FontWeight.w800` or `w700`, tight `-0.3` letter spacing on headers).
  - Technical labels, badges, counters, IDs: `LarrbiTheme.mono(color: ..., size: 8.5..12, weight: FontWeight.w700)`.

## Signature UI Patterns

For full Dart widget snippets and exact spacing/alpha values, read [references/component-recipes.md](./references/component-recipes.md).

### 1. Cloud Identity Hero Card
- Outer card: `padding: EdgeInsets.all(16)`, `borderRadius: BorderRadius.circular(22)`, top-left to bottom-right gradient (`[LarrbiPalette.darkSurfaceHigh, tokens.surface]` in dark; `[tokens.surface, tokens.surfaceHigh]` in light), `1px` `tokens.border`.
- Identity row: `TyfsAvatarBadge(size: 52..54)` + `14px` gap + name (`Flexible`, ellipsis) + inline pill badge (`padding: horizontal 7, vertical 2.5`, `radius: 8`, `tokens.accent.withAlpha(32)` fill, `110` border) pairing a `12px` duotone cloud-storage SVG (`kCloudStorageIconAsset`) with `8.5px` mono `'CLOUD'`.
- Optional sub-strip: `Wrap` of tiny status chips (`EMAIL VERIFIED`, `JOINED ...`) and a compact copyable mono bar (`ACCOUNT ID` + `COPY`).

### 2. Primary Button + 3 Quick-Access Squircle Row
- Layout: Single `Row` with `Expanded` main button on the left (`height: 42`, `radius: 14`, `tokens.surfaceHigh`, `tokens.accent.withAlpha(90)` border, `17px` SVG + `8px` gap + bold label) followed by three `42x42` squircle icon buttons (`radius: 14`, `8px` gaps, `19px` color-coded duotone SVG, `Tooltip` + `Semantics`, inline `16px` `CircularProgressIndicator` when async).
- Verified budget: Three `42px` buttons + three `8px` gaps occupy `150px`, leaving `>= 142px` for the primary label at `360px` phone width with zero horizontal overflow.

### 3. Full-Screen Grouped Settings Hub
- Transition: `PageRouteBuilder(fullscreenDialog: true)` with `240ms` `Curves.easeOutCubic` fade + subtle `Offset(0, 0.04)` upward slide.
- Header: `38x38` tinted icon container (`radius: 12`) + Title (`titleLarge`, `w800`) + mono subtitle + `40x40` circular close button (`TyfsIconGlyph.close`).
- Body: `ListView` (`LarrbiScrollPhysics.sheet`, `padding: fromLTRB(18, 4, 18, 42)`):
  - Dismissible status banner (`accent` or `coralRed` tint at alpha `24`, border alpha `110`).
  - Uppercase mono section labels (`padding: fromLTRB(4, 20, 4, 8)`, `size: 9.5`).
  - Grouped cards (`tokens.surface`, `radius: 20`, `clipBehavior: Clip.antiAlias`) with `Divider(height: 1, indent: 62, color: tokens.border)` between rows.
  - Action rows: `36x36` rounded-11 tinted icon tile (`alpha 26` fill, `alpha 70` border) + title/subtitle + optional trailing mono pill, loading spinner, or `chevron_right_rounded`.

### 4. Bottom-Sheet Credential & Backup Modals
- Wrap modal content in `Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom))` and `SafeArea(top: false)` so keyboards never clip fields.
- Surface: `tokens.sheet`, `BorderRadius.vertical(top: Radius.circular(26))`, `tokens.border`.
- Inputs: `filled: true`, `fillColor: tokens.surface`, `OutlineInputBorder(borderRadius: BorderRadius.circular(14))`.
- Inline validation: Show a full-width `_ModalErrorBanner` (`coralRed` alpha `24` fill / `110` border) inside the modal and keep the modal open until valid.
- Password inputs: Include visibility toggle suffix icons and a 4-segment strength bar powered by `AuthCrypto.evaluatePasswordStrength`.

### 5. 3-Step QR Reticle & Pairing Flow
- Segmented mode toggle (`tokens.surface` container, `padding: 4`, `radius: 14`; active tab `tokens.surfaceHigh` with `tokens.border`).
- Step 1 (`scan`): Viewfinder card with custom 4-corner rounded reticle painter (`strokeWidth: 2.4`, `tokens.accent`) + centered `28px` QR SVG, paired with a monospace `XXX-XXX` input (`size: 20`, `letterSpacing: 3.0`, centered) and live `N / 6` counter dot (`#4ADE80` when ready).
- Step 2 (`confirm`): Signed-in user identity + key/value metadata rows (`New device`, `IP address`, `Pairing code`, live countdown) + full-width primary `FilledButton` and coral `OutlinedButton`.
- Step 3 (`done`): `56x56` green check medallion (`#4ADE80` alpha `28` fill / `120` border) + concise summary + primary close CTA + secondary text action.

## Duotone SVG Icon Standard

Every custom icon in this UI system follows the Jiggicons duotone convention:

1. Create a `24x24` `.svg` file in `larrbi_app/assets/icons/jigg_<name>.svg` using `fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"` and translucent inner fills (`fill="#FFFFFF" fill-opacity="0.20..0.34"`).
2. Mirror the exact SVG string in `kInlineSvgIcons` inside `larrbi_app/lib/shared/widgets/inline_svg_icons.dart` with a `k<Name>IconAsset` constant so Hot Reload renders immediately without an asset-manifest rebuild.
3. Render via `buildInlineOrAssetSvg(asset, size: ..., colorFilter: ColorFilter.mode(color, BlendMode.srcIn))`.
4. Emit tactile audio/haptics on every tap via `JiggFeedback.playTap(ref)`.

## Responsive & Layout Guardrails

- **Always constrain row text**: Inside any horizontal `Row` containing a label and a badge/counter/timestamp, wrap the primary `Text` in `Expanded` (or `Flexible`) with `maxLines: 1, overflow: TextOverflow.ellipsis`. Never put two unconstrained `Text` widgets around a `Spacer()` on mobile cards.
- **Stack long metadata**: For card headers with dynamic timestamps (e.g., `"Larrbi Cloud Snapshot"` + `"Dec 10, 2026 · 23:40"`), stack the timestamp cleanly underneath the title in a `Column` inside `Expanded` instead of fighting for horizontal width.
- **Assign stable keys**: Put `Key(...)` on pages, scroll views, buttons, inputs, banners, and SVG icons so widget tests can drive every interaction and target the right `Scrollable` when pages are stacked on the root navigator.

## Verification Steps

After building or modifying any screen using this UI pattern, run from `larrbi_app/`:

1. Static analysis (must exit `0` with zero warnings):
   ```powershell
   flutter analyze lib/features/profile lib/shared/widgets/inline_svg_icons.dart
   ```
2. Widget verification at both compact (`360x780`) and standard (`393x852`) viewports with `expect(tester.takeException(), isNull)` to catch any `RenderFlex` overflow:
   ```powershell
   flutter test test/account_settings_and_qr_test.dart test/account_and_menu_test.dart
   ```

## Reference Implementation Files

- Hero card & 4-button action row: `larrbi_app/lib/features/profile/profile_menu_sheet.dart`
- Full-screen settings hub & bottom-sheet modals: `larrbi_app/lib/features/profile/account_settings_page.dart`
- 3-step QR device login & reticle stage: `larrbi_app/lib/features/profile/qr_device_login_sheet.dart`
- Pure-Dart ISO/IEC 18004 QR renderer: `larrbi_app/lib/shared/widgets/qr_code_painter.dart`
- Inline duotone SVG registry: `larrbi_app/lib/shared/widgets/inline_svg_icons.dart`
