# Larrbi Cloud Account UI — Component Recipes

Detailed Dart layout specs, alpha values, and reusable templates backing `SKILL.md`.

## 1. Radius, Elevation & Alpha Cheat Sheet

| Element | Radius | Fill | Border |
| :--- | :--- | :--- | :--- |
| Hero card | `22` | Linear gradient (`darkSurfaceHigh → surface` / `surface → surfaceHigh`) | `1px tokens.border` |
| Grouped settings card | `20` | `tokens.surface` | `1px tokens.border` |
| Modal bottom sheet | top `26` | `tokens.sheet` | `1px tokens.border` |
| Primary & quick buttons | `14` | `tokens.surfaceHigh` | `tokens.accent.withAlpha(90)` (primary) / `tokens.border` (quick) |
| Form fields & banners | `14` | `tokens.surface` (fields) / `color.withAlpha(24)` (banners) | `tokens.border` / `color.withAlpha(110)` |
| Header icon tile (`38x38`) | `12` | `accent.withAlpha(28..30)` | `accent.withAlpha(80..90)` |
| Row icon tile (`36x36`) | `11` | `accent.withAlpha(26)` | `accent.withAlpha(70)` |
| Cloud badge pill | `8` | `tokens.accent.withAlpha(32)` | `tokens.accent.withAlpha(110)` |
| Micro status chip | `6` | `color.withAlpha(24)` | `color.withAlpha(80)` |

## 2. Cloud Account Badge Pill

```dart
Container(
  key: const Key('profile_account_badge'),
  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
  decoration: BoxDecoration(
    color: tokens.accent.withAlpha(32),
    borderRadius: BorderRadius.circular(8),
    border: Border.all(color: tokens.accent.withAlpha(110)),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      buildInlineOrAssetSvg(
        kCloudStorageIconAsset,
        key: const Key('profile_account_cloud_icon'),
        size: 12,
        colorFilter: ColorFilter.mode(tokens.accent, BlendMode.srcIn),
      ),
      const SizedBox(width: 4),
      Text(
        'CLOUD',
        style: LarrbiTheme.mono(
          color: tokens.accent,
          size: 8.5,
          weight: FontWeight.w700,
        ),
      ),
    ],
  ),
)
```

## 3. Primary Left Button + 3 Quick-Access Squircle Row

```dart
Row(
  children: [
    Expanded(
      child: Semantics(
        button: true,
        label: 'Account Settings',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTapPrimary,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              color: tokens.surfaceHigh,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tokens.accent.withAlpha(90)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                buildInlineOrAssetSvg(
                  kAccountSettingsIconAsset,
                  size: 17,
                  colorFilter: ColorFilter.mode(tokens.accent, BlendMode.srcIn),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Account Settings',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      color: tokens.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    const SizedBox(width: 8),
    _QuickSquircleButton(
      tooltip: 'QR login · Sign in another device',
      svgAsset: kQrCodeIconAsset,
      accent: LarrbiPalette.iceCyan,
      onTap: onTapQr,
    ),
    const SizedBox(width: 8),
    _QuickSquircleButton(
      tooltip: 'Sync with Larrbi Cloud',
      svgAsset: kCloudSyncIconAsset,
      accent: tokens.accent,
      isLoading: isSyncing,
      onTap: onTapSync,
    ),
    const SizedBox(width: 8),
    _QuickSquircleButton(
      tooltip: 'Security & password',
      svgAsset: kSecurityShieldIconAsset,
      accent: LarrbiPalette.sunnyYellow,
      onTap: onTapSecurity,
    ),
  ],
)
```

## 4. Grouped Settings Card & Action Row

- Separate children inside `_AccountGroupCard` automatically with `Divider(height: 1, indent: 62, color: tokens.border)` (aligning the hairline right under the row text start: `14px` horizontal padding + `36px` icon tile + `12px` gap = `62px`).
- Give every row `InkWell(onTap: onTap)` with `padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13)`.
- Use `LarrbiPalette.coralRed` for destructive titles (`Sign out of this device`, `Sign out of all devices`) and confirmation dialogs for irreversible/global actions.

## 5. Duotone SVG Template (`24x24`)

```xml
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"
     stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <!-- Primary duotone shape: fill-opacity 0.20..0.24 -->
  <path d="..." fill="#FFFFFF" fill-opacity="0.22"/>
  <!-- Secondary interior accent: fill-opacity 0.28..0.34 or crisp 1.4..1.55 stroke -->
  <rect x="..." y="..." width="..." height="..." rx="..." fill="#FFFFFF" fill-opacity="0.32" stroke-width="1.4"/>
</svg>
```

## 6. Scrolling Stacked Routes in Widget Tests

When a full-screen page (such as `AccountSettingsPage`) is pushed onto `rootNavigator` above `ProfileMenuSheet`, always give the inner `ListView` a unique `Key` and pass a scoped `scrollable` finder to `tester.scrollUntilVisible`:

```dart
await tester.scrollUntilVisible(
  find.byKey(const Key('account_sign_out_button')),
  300,
  scrollable: find.descendant(
    of: find.byKey(const Key('account_settings_scroll_view')),
    matching: find.byType(Scrollable),
  ),
);
```
