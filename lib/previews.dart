import 'package:device_preview/device_preview.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/models/media_track.dart';
import 'core/theme/skift_theme.dart';
import 'features/auth/auth_screen.dart';
import 'features/deck/deck_screen.dart';
import 'features/explore/explore_screen.dart';
import 'features/onboarding/intro_screen.dart';
import 'features/player/now_playing_sheet.dart';
import 'features/player/widgets/fx_console_sheet.dart';
import 'features/player/widgets/waveform_scrubber.dart';
import 'features/pulse/pulse_screen.dart';
import 'features/shell/mobile_shell.dart';
import 'features/tuner/tuner_screen.dart';
import 'shared/widgets/source_badge.dart';
import 'shared/widgets/track_artwork.dart';
import 'shared/widgets/tyfs_widgets.dart';

/// Custom MultiPreview rendering both Obsidian Dark (TYFS) and Editorial Paper
/// (Light) mobile frames side-by-side inside the IDE Flutter Widget Preview pane.
final class SkiftMobilePreview extends MultiPreview {
  const SkiftMobilePreview({
    required this.name,
    this.group = 'Skift Screens',
    this.size = const Size(393, 852),
  });

  final String name;
  final String group;
  final Size size;

  @override
  List<Preview> get previews => const [
        Preview(brightness: Brightness.dark),
        Preview(brightness: Brightness.light),
      ];

  @override
  List<Preview> transform() {
    final basePreviews = super.transform();
    return basePreviews.map((preview) {
      final modeLabel = preview.brightness == Brightness.dark
          ? 'Obsidian Dark'
          : 'Paper Light';
      final builder = preview.toBuilder()
        ..group = group
        ..name = '$name · $modeLabel'
        ..size = size;
      return builder.build();
    }).toList();
  }
}

Widget _wrapMobileFrame(
  Widget child, {
  Brightness? brightness,
  bool minimal = true,
}) {
  final themeMode = switch (brightness) {
    Brightness.dark => ThemeMode.dark,
    Brightness.light => ThemeMode.light,
    null => ThemeMode.system,
  };
  return ProviderScope(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: SkiftTheme.light(minimal: minimal),
      darkTheme: SkiftTheme.dark(minimal: minimal),
      themeMode: themeMode,
      home: child,
    ),
  );
}

Widget _wrapHardwareDeviceFrame({
  required DeviceInfo device,
  required Widget screen,
  Brightness brightness = Brightness.dark,
}) {
  return ColoredBox(
    color: SkiftPalette.darkCanvas,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: DeviceFrame(
          device: device,
          isFrameVisible: true,
          orientation: Orientation.portrait,
          screen: _wrapMobileFrame(screen, brightness: brightness),
        ),
      ),
    ),
  );
}

// ============================================================================
// TYFS FIRST-TIME INTRO SCREEN PREVIEWS
// ============================================================================

@Preview(
  name: 'iPhone 16 Pro Max · First-Time Intro (TYFS)',
  group: 'TYFS Intro Flow',
  size: Size(440, 920),
  brightness: Brightness.dark,
)
Widget previewIntroIphoneFrame() => _wrapHardwareDeviceFrame(
      device: Devices.ios.iPhone16ProMax,
      screen: const SkiftIntroScreen(initialPage: 0),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Intro Slide 1 · 3D Hear Your Sound',
  group: 'TYFS Intro Flow',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewIntroSlide1() => _wrapMobileFrame(
      const SkiftIntroScreen(initialPage: 0),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Intro Slide 2 · 3D Unified Discovery',
  group: 'TYFS Intro Flow',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewIntroSlide2() => _wrapMobileFrame(
      const SkiftIntroScreen(initialPage: 1),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Intro Slide 3 · 3D Hi-Res Sound Lab',
  group: 'TYFS Intro Flow',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewIntroSlide3() => _wrapMobileFrame(
      const SkiftIntroScreen(initialPage: 2),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Intro Slide 4 · App UI',
  group: 'TYFS Intro Flow',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewIntroSlide4() => _wrapMobileFrame(
      const SkiftIntroScreen(initialPage: 3),
      brightness: Brightness.dark,
    );

// ============================================================================
// REAL HARDWARE iPHONE & ANDROID FRAMES (YT Music Layout × TYFS Style)
// ============================================================================

@Preview(
  name: 'iPhone 16 Pro Max · YT Music × TYFS Dark',
  group: 'Phone Frames (iOS & Android)',
  size: Size(440, 920),
  brightness: Brightness.dark,
)
Widget previewIphone16ProMaxDark() => _wrapHardwareDeviceFrame(
      device: Devices.ios.iPhone16ProMax,
      screen: const MobileShell(),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Google Pixel 9 Pro XL · YT Music × TYFS Dark',
  group: 'Phone Frames (iOS & Android)',
  size: Size(440, 920),
  brightness: Brightness.dark,
)
Widget previewPixel9ProXlDark() => _wrapHardwareDeviceFrame(
      device: Devices.android.googlePixel9ProXL,
      screen: const MobileShell(),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Samsung Galaxy S25 · Editorial Paper Light',
  group: 'Phone Frames (iOS & Android)',
  size: Size(440, 920),
  brightness: Brightness.light,
)
Widget previewGalaxyS25Light() => _wrapHardwareDeviceFrame(
      device: Devices.android.samsungGalaxyS25,
      screen: const MobileShell(),
      brightness: Brightness.light,
    );

// ============================================================================
// INDIVIDUAL SCREEN & COMPONENT PREVIEWS
// ============================================================================

@SkiftMobilePreview(name: 'Full Mobile Shell')
Widget previewMobileShell() => _wrapMobileFrame(const MobileShell());

@Preview(
  name: 'Home Speed Dial · Obsidian Dark',
  group: 'Skift Screens',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewPulseDark() => _wrapMobileFrame(
      const Scaffold(body: SafeArea(child: PulseScreen())),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Unified Explore Search',
  group: 'Skift Screens',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewExplore() => _wrapMobileFrame(
      const Scaffold(body: SafeArea(child: ExploreScreen())),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Live Radio Tuner',
  group: 'Skift Screens',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewTuner() => _wrapMobileFrame(
      const Scaffold(body: SafeArea(child: TunerScreen())),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Sound Lab · Flagship DAW Console',
  group: 'Skift Screens',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewDeck() => _wrapMobileFrame(
      const Scaffold(body: SafeArea(child: DeckScreen())),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Sound Lab · Wide Studio Rack',
  group: 'Skift Screens',
  size: Size(840, 852),
  brightness: Brightness.dark,
)
Widget previewDeckWide() => _wrapMobileFrame(
      const Scaffold(body: SafeArea(child: DeckScreen())),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'Now Playing Modal',
  group: 'Player & Studio',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewNowPlaying() => _wrapMobileFrame(
      const Scaffold(body: NowPlayingSheet()),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'FX & AutoEQ Console',
  group: 'Player & Studio',
  size: Size(393, 620),
  brightness: Brightness.dark,
)
Widget previewFxConsole() => _wrapMobileFrame(
      const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(16),
          child: FxConsolePanel(),
        ),
      ),
      brightness: Brightness.dark,
    );

@Preview(
  name: 'TYFS Badges, Scrubber & Donut',
  group: 'Components',
  size: Size(380, 260),
  brightness: Brightness.dark,
)
Widget previewWaveformAndBadges() => _wrapMobileFrame(
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Row(
                children: [
                  TrackArtwork(imageUrl: '', seed: 101, size: 46, radius: 12),
                  SizedBox(width: 10),
                  SourceBadge(provider: TrackProvider.ytmusic),
                  SizedBox(width: 6),
                  SourceBadge(provider: TrackProvider.soundcloud),
                  SizedBox(width: 6),
                  SourceBadge(provider: TrackProvider.radio),
                  SizedBox(width: 6),
                  SourceBadge(provider: TrackProvider.server),
                ],
              ),
              const SizedBox(height: 16),
              WaveformScrubber(
                progress: 0.42,
                duration: const Duration(minutes: 3),
                onSeekFraction: (_) {},
              ),
              const SizedBox(height: 14),
              const TyfsHatchedBar(height: 14, fraction: 0.72),
            ],
          ),
        ),
      ),
      brightness: Brightness.dark,
    );

// ============================================================================
// ============================================================================
// FULL AUTH SECTION PREVIEWS (Minimal Monochrome, Standard & Split Studio)
// ============================================================================

@Preview(
  name: 'Sign In Section · Minimal Dark',
  group: 'Auth Flow',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewAuthSignInDark() => _wrapMobileFrame(
      const AuthScreen(initialMode: AuthMode.signIn),
      brightness: Brightness.dark,
      minimal: true,
    );

@Preview(
  name: 'Sign Up Section · Minimal Dark',
  group: 'Auth Flow',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewAuthSignUpDark() => _wrapMobileFrame(
      const AuthScreen(initialMode: AuthMode.signUp),
      brightness: Brightness.dark,
      minimal: true,
    );

@Preview(
  name: 'Sign In Section · Minimal Light',
  group: 'Auth Flow',
  size: Size(393, 852),
  brightness: Brightness.light,
)
Widget previewAuthSignInLight() => _wrapMobileFrame(
      const AuthScreen(initialMode: AuthMode.signIn),
      brightness: Brightness.light,
      minimal: true,
    );

@Preview(
  name: 'Sign In Section · Standard Dark',
  group: 'Auth Flow',
  size: Size(393, 852),
  brightness: Brightness.dark,
)
Widget previewAuthSignInStandardDark() => _wrapMobileFrame(
      const AuthScreen(initialMode: AuthMode.signIn),
      brightness: Brightness.dark,
      minimal: false,
    );

@Preview(
  name: 'Sign In Split Studio · Minimal Dark',
  group: 'Auth Flow',
  size: Size(960, 720),
  brightness: Brightness.dark,
)
Widget previewAuthSplitMinimalDark() => _wrapMobileFrame(
      const AuthScreen(initialMode: AuthMode.signIn),
      brightness: Brightness.dark,
      minimal: true,
    );
