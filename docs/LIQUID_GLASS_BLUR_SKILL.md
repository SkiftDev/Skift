---
name: larrbi-liquid-glass-blur
description: >-
  Reusable Apple/iOS-grade Liquid Glass blur recipe for Flutter floating modals,
  popovers, and cards in larrbi_app. Delivers balanced translucent depth, subtle
  specular sheen without milky top/bottom haze, crisp shadowed typography, and
  spring scale+fade transitions. Reference: lib/features/player/widgets/quality_picker_sheet.dart.
---

# Larrbi Liquid Glass Blur Skill

Use this recipe whenever building or restyling floating modals, popovers, or elevated cards in `larrbi_app` that need the exact **Audio Quality Liquid Glass** look.

## Exact Optical Tokens

| Layer / Property | Dark Mode | Light Mode |
| --- | --- | --- |
| **Backdrop blur** | `ui.ImageFilter.blur(sigmaX: 27, sigmaY: 27)` | `ui.ImageFilter.blur(sigmaX: 27, sigmaY: 27)` |
| **Corner radius** | `28` (outer modal), `14–17` (inner platters) | `28` (outer modal), `14–17` (inner platters) |
| **Outer shadow** | `Colors.black.withAlpha(76)`, blur `36`, spread `-2`, offset `(0, 14)` | `Colors.black.withAlpha(24)`, blur `36`, spread `-2`, offset `(0, 14)` |
| **Outer rim** | `Colors.white.withAlpha(64)`, width `0.65` | `Colors.white.withAlpha(216)`, width `0.65` |
| **Body gradient** (`topLeft → bottomRight`, stops `0.0, 0.45, 1.0`) | `0xFF232733@128` → `0xFF1A1E29@142` → `0xFF10131C@158` | `white@218` → `0xFFF6F7FC@204` → `white@224` |
| **Diagonal specular** (`topLeft → bottomRight`, stops `0.0, 0.18, 0.86, 1.0`) | `white@20`, `white@5`, `transparent`, `white@4` | `white@96`, `white@28`, `transparent`, `white@26` |
| **Meniscus rim glint** (`topCenter → bottomCenter`, stops `0.0, 0.05, 0.96, 1.0`) | `white@18`, `transparent`, `transparent`, `white@4` | `white@88`, `transparent`, `transparent`, `white@24` |
| **Inner platter fill / border** | `white@20` / `white@44` (`0.55px`) | `white@192` / `white@244` (`0.55px`) |
| **Inner hairline divider** | `white@24` (`0.5px`) | `black@16` (`0.5px`) |
| **Primary / muted ink** | `Colors.white` / `white@206` | `Color(0xFF0B0C10)` / `Color(0xFF3C3C43)` |
| **Text contrast shadow** | `Shadow(color: Color(0x88000000), blurRadius: 7, offset: Offset(0, 0.8))` | `null` |
| **Dialog barrier scrim** | `Colors.black.withAlpha(22)` | `Colors.black.withAlpha(22)` |

## Drop-In Flutter Shell

```dart
final ui.ImageFilter _kLiquidGlassBlur =
    ui.ImageFilter.blur(sigmaX: 27, sigmaY: 27);

Widget buildLiquidGlassShell({
  required bool isDark,
  required Widget child,
  double radius = 28,
}) {
  final borderRadius = BorderRadius.all(Radius.circular(radius));
  return Container(
    decoration: BoxDecoration(
      borderRadius: borderRadius,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withAlpha(isDark ? 76 : 24),
          blurRadius: 36,
          spreadRadius: -2,
          offset: const Offset(0, 14),
        ),
      ],
    ),
    child: RepaintBoundary(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: _kLiquidGlassBlur,
          child: Stack(
            children: [
              // 1. Balanced translucent glass body (uniform top-to-bottom contrast)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      stops: const [0.0, 0.45, 1.0],
                      colors: isDark
                          ? [
                              const Color(0xFF232733).withAlpha(128),
                              const Color(0xFF1A1E29).withAlpha(142),
                              const Color(0xFF10131C).withAlpha(158),
                            ]
                          : [
                              Colors.white.withAlpha(218),
                              const Color(0xFFF6F7FC).withAlpha(204),
                              Colors.white.withAlpha(224),
                            ],
                    ),
                    border: Border.all(
                      color: Colors.white.withAlpha(isDark ? 64 : 216),
                      width: 0.65,
                    ),
                  ),
                ),
              ),
              // 2. Subtle diagonal wet-glass specular sweep (no top/bottom haze)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: borderRadius,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        stops: const [0.0, 0.18, 0.86, 1.0],
                        colors: [
                          Colors.white.withAlpha(isDark ? 20 : 96),
                          Colors.white.withAlpha(isDark ? 5 : 28),
                          Colors.transparent,
                          Colors.white.withAlpha(isDark ? 4 : 26),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // 3. Tight top & bottom meniscus rim glint
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: borderRadius,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.05, 0.96, 1.0],
                        colors: [
                          Colors.white.withAlpha(isDark ? 18 : 88),
                          Colors.transparent,
                          Colors.transparent,
                          Colors.white.withAlpha(isDark ? 4 : 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}
```

## Non-Negotiable Rules

1. **Avoid milky top/bottom wash**: Keep dark-mode top body tone neutral-dark (`0xFF232733`), keep specular alphas low (`≤ 20` top, `≤ 4` bottom), and keep meniscus stops tight (`0.05` / `0.96`).
2. **Never drop opaque dark slabs inside clear glass**: Inner sections use `Colors.white.withAlpha(isDark ? 20 : 192)` with `0.55px` frosted borders (`white@44` dark / `white@244` light).
3. **Keep text razor-sharp over bright art**: Always pair dark-mode white text (`white` / `white@206`) with the soft drop shadow (`Color(0x88000000)`, blur `7`, offset `(0, 0.8)`).
4. **Animate cleanly without overshoot crashes**: Use `showGeneralDialog` with separate `FadeTransition(Curves.easeOutCubic)` and `ScaleTransition(0.90 → 1.0, MinxM3ePlayerMotion.expressiveSpring)` — never feed an overshooting spring into `FadeTransition`.
5. **Cache the blur & isolate repaints**: Keep `ImageFilter.blur` in a top-level `final` and wrap `ClipRRect → BackdropFilter` in a `RepaintBoundary`.
