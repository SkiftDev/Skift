# Build Skift

Skift's original software and the combined application are licensed under [GNU GPL version 3 only](LICENSE). See [NOTICE](NOTICE) and [third-party terms](THIRD_PARTY_NOTICES.md). The following instructions target Android. This source includes the two local Flutter audio forks.

## Android

The development toolchain uses Flutter 3.50.2 (Dart 3.14.2), JDK 17, Android SDK platform 37, NDK 28.2.13676358 and CMake 3.22.1. Use the checked-in Gradle 9.5.0 wrapper. Install Flutter's Android prerequisites, accept the relevant SDK terms and run these commands from the project root. Windows desktop support requires permission to create symbolic links on Windows.

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter test test/skift_licenses_test.dart test/app_font_settings_test.dart
flutter build apk --debug --target-platform android-arm64
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

Use a test device with a compatible ABI and signing identity. Keep existing user data backed up. A different signing key cannot update an installed copy in place. The current Gradle configuration signs release builds with the debug key. Configure your own production signing outside version control before shipping a binary.

A first build needs network access for Pub, Gradle, Maven, JitPack and native libraries. The optional Discord partner SDK is excluded unless both a local AAR and an application ID are present. Keep proprietary SDK binaries and signing material outside this source tree. Service integrations may require separate credentials or permission. See [app configuration](lib/core/config/app_config.dart) for build-time settings.

## Optional root audio module

The Android asset contains both ARM variants and a source directory. To regenerate the ZIP, use Python 3.10+ and the NDK above. Set ANDROID_NDK_HOME to the NDK version directory or pass it with --ndk.

```sh
python root_module/build.py --output android/app/src/main/assets/root_modules/SkiftSoundLab-RootDSP-v1.0.zip
```

You can also extract the packaged ZIP, enter its source directory and run `python build.py`. The output goes to build/ there. Building the ZIP requires no device or elevated privileges.

## Distributing builds

Keep an exact source snapshot for each binary. Include the project, forks, local changes, build configuration and scripts, plus the source of covered dependencies as required by [GPLv3 §§1 and 6](LICENSE). Offer equivalent access to the complete corresponding source alongside the download at no additional charge. A moving repository branch alone cannot identify the code for a specific binary.

For a release, pass `--dart-define=SKIFT_SOURCE_URL=...` with the actual URL of that release's source to the Flutter build. Check it under **About Skift** and test **Open-source licenses** on the device. The default points to the project repository. Verify access as a recipient. See the [release checklist](docs/licensing/README.md) for library relinking, third-party rights and other outstanding checks.

| Build input | Source reference |
| --- | --- |
| Flutter | [7ba05ddf9b](https://github.com/flutter/flutter/tree/7ba05ddf9b7af365a5d690bd7c42718d74a17a75) |
| Dart packages | [pubspec.lock](pubspec.lock) and [packages](packages/) |
| Android dependencies | [Gradle configuration](android/app/build.gradle.kts) and [audit snapshot](docs/licensing/android-release.tsv) |
| usbdac 0.2.6 | [f80af270](https://github.com/johnneerdael/usbdac/tree/f80af2701ef7bf253eddd18a77142ff9aad7d90c) |
| InnerTubeX v0.13.2 | [23514283](https://github.com/MetrolistGroup/innertubex/tree/23514283ce75ee77d3a383bfe8c897cdd70c2a1d) |
| QuackJS 0.1.4 | [d867d98f](https://github.com/MetrolistGroup/quackjs/tree/d867d98f9f2562009399cdfecd67e626a086f878) |
| libusb 1.0.27 and Oboe 1.11.0 | [Pinned URLs and checksums](android/app/src/main/cpp/CMakeLists.txt) |
