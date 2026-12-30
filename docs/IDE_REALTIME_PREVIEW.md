# Larrbi Mobile — Requirements & Real-Time UI Preview Guide (VS Code / Antigravity IDE)

This guide covers the exact SDK requirements, IDE extensions, and workflows to design and preview the **Larrbi Flutter App** (`Android` + `iOS`) in real time inside VS Code / Antigravity on Windows 11.

---

## 1. Current Machine Audit (Checked on this Windows 11 Host)

| Requirement | Status Found | Needed For |
| :--- | :--- | :--- |
| VS Code (`1.144.1`) + Antigravity | Installed | IDE host |
| Google Chrome / Edge | Installed | Instant Flutter Web & `DevicePreview` UI rendering |
| `winget` | Installed | One-command installation of missing SDKs |
| **Git for Windows** | Missing | Required by Flutter SDK & `pub get` |
| **Flutter SDK (Stable 3.38+)** | Missing | Dart compiler, Hot Reload, Android/iOS builds, Widget Previewer |
| **Java JDK 17** | Missing | Android Gradle builds |
| **Android Studio + Android SDK** | Missing | Android Emulator, `adb`, SDK Platform 35, Android builds |
| **macOS + Xcode 16 + CocoaPods** | N/A on Windows | Compiling/signing the `ios/` target (use macOS locally or Codemagic/GitHub Actions macOS runners) |

---

## 2. Install System Requirements (PowerShell on Windows 11)

Run in an elevated or normal PowerShell terminal, then **restart your terminal and IDE**:

```powershell
# 1. Install Git (required by Flutter)
winget install --id Git.Git -e --source winget

# 2. Install Microsoft OpenJDK 17 (required by Android Gradle)
winget install --id Microsoft.OpenJDK.17 -e --source winget

# 3. Install Android Studio (includes Android SDK, Emulator, and Command-Line Tools)
winget install --id Google.AndroidStudio -e --source winget

# 4. Download & install Flutter SDK (Stable) into C:\src\flutter
New-Item -ItemType Directory -Force C:\src | Out-Null
git clone https://github.com/flutter/flutter.git -b stable C:\src\flutter

# Add C:\src\flutter\bin to User PATH
[Environment]::SetEnvironmentVariable(
  "Path",
  [Environment]::GetEnvironmentVariable("Path", "User") + ";C:\src\flutter\bin",
  "User"
)
```

After reopening PowerShell:

```powershell
# Verify toolchain and accept Android SDK licenses
flutter doctor --android-licenses
flutter doctor -v
```

### First-Time Bootstrap of `larrbi_app`

Because Flutter was not yet installed when this codebase was generated, run this once inside `c:\xampp\htdocs\Larrbi-App\larrbi_app` to generate binary platform wrappers (`android/gradlew`, `gradle-wrapper.jar`, `ios/Runner.xcodeproj`, `web/index.html`) **without overwriting** any of our custom files:

```powershell
cd c:\xampp\htdocs\Larrbi-App\larrbi_app
flutter create --platforms=android,ios,web,windows --org com.larrbi --project-name larrbi_app .
flutter pub get
flutter analyze
flutter test
```

> `flutter create .` only creates missing platform boilerplate files and preserves all existing customized files (`pubspec.yaml`, `lib/*`, `AndroidManifest.xml`, `build.gradle.kts`, `MainActivity.kt`, `Info.plist`, `Podfile`).

---

## 3. Required IDE Extensions (VS Code / Antigravity)

Workspace recommendations are already pre-wired in `.vscode/extensions.json`. Install them via CLI or the Extensions sidebar (`Ctrl+Shift+X`):

```powershell
code --install-extension Dart-Code.flutter
code --install-extension Dart-Code.dart-code
code --install-extension usernamehw.errorlens
code --install-extension Nash.awesome-flutter-snippets
code --install-extension robert-brunhage.flutter-riverpod-snippets
```

What each extension gives you:
- **`Dart-Code.flutter`** — Hot Reload on Save (`Ctrl+S`), Device Selector, Flutter Outline, Widget Inspector, DevTools, and the **Flutter Widget Preview** sidebar pane.
- **`Dart-Code.dart-code`** — Dart language server, inline color swatches, quick fixes, and debugger.
- **`usernamehw.errorlens`** — Instant inline compiler/lint diagnostics while editing UI widgets.
- **`Nash.awesome-flutter-snippets`** & **`robert-brunhage.flutter-riverpod-snippets`** — Fast Stateless/Stateful/ConsumerWidget scaffolding.

---

## 4. Three Ways to View the App UI in Real Time inside this IDE

Workspace `.vscode/settings.json` already enables `"dart.flutterHotReloadOnSave": "all"`.

### Mode A — Multi-Device Interactive Frame (Fastest on Windows — Shows BOTH iPhone & Android!)
Uses `lib/main_preview.dart` (`device_preview`) with Chrome or Windows Desktop so you can preview **iPhone and Android screen sizes, notches, safe areas, dark/light Carbon/Paper themes, and orientation** on Windows with sub-second Hot Reload:
1. Open `c:\xampp\htdocs\Larrbi-App\larrbi_app` in VS Code / Antigravity.
2. Open **Run & Debug (`Ctrl+Shift+D`)** and pick **`Larrbi UI Preview (iPhone & Android Frame - Chrome)`** (or run `flutter run -t lib/main_preview.dart -d chrome`).
3. Edit any widget in `lib/features/` and press **`Ctrl+S`** — the phone frame updates live.
4. Keep Chrome docked side-by-side with the IDE (or open Simple Browser inside VS Code pointing at the Flutter dev URL).

### Mode B — Native IDE Widget Previewer (Pre-Wired in `lib/previews.dart`)
With Flutter Stable (3.38+ / 3.47+) and `Dart-Code.flutter`:
1. `lib/previews.dart` is already populated with `@Preview` and `@LarrbiMobilePreview` annotations covering **Mobile Shell**, **Pulse (Dark & Light)**, **Explore**, **Live Radio Tuner**, **Deck**, **Now Playing Modal**, **FX Console**, and **Waveform Scrubber**.
2. Click the **Flutter Widget Preview** tab in the IDE sidebar (or run `flutter widget-preview start`).
3. Toggle **Filter previews by selected file** if you want to view all previews while editing another screen.

### Mode C — Live Android Emulator / Physical Phone Mirrored Inside This IDE (Android Device Hub)
Because you installed the **Android CLI** plugin, you can manage AVDs and mirror live Android screens directly inside Antigravity's **Android Device Hub** side pane without switching windows:
1. Install the `android` CLI on Windows (lightweight alternative or companion to Android Studio):
   ```cmd
   curl -fsSL https://dl.google.com/android/cli/latest/windows_x86_64/install.cmd -o "%TEMP%\i.cmd" && "%TEMP%\i.cmd"
   ```
2. Install Android SDK components or create/start an emulator via `android sdk install ...` / `android emulator create` (or from the **Android Device Hub** pane), then click **Mirror** to see live touch/video right in the IDE.
3. Start Apache + MySQL in XAMPP so `Larrbi Web` is reachable at `http://localhost/Larrbi-App/Larrbi%20Web`.
4. Launch **`Larrbi Mobile (Android Emulator -> Local XAMPP)`** from Run & Debug (`10.0.2.2` maps automatically to host localhost).
5. In the **Deck** tab, turn off **IDE Preview / Demo Mode** and tap **SAVE & TEST API.PHP**.

---

## 5. Building & Testing for iOS from Windows

Windows cannot run Xcode or the iOS Simulator locally (an Apple platform restriction), but this codebase is already iOS-ready (`ios/Runner/Info.plist` with `UIBackgroundModes: audio`, 120Hz ProMotion enabled, `ios/Podfile` targeting iOS 14.0):
- **UI/UX design on Windows:** Use Mode A (`main_preview.dart`) switched to **iPhone** frames to verify iOS safe areas, Cupertino-friendly spacing, and typography in real time.
- **Compiling & TestFlight / IPA builds:** Use a Mac with Xcode (`flutter build ipa`) or automated macOS CI (**Codemagic** or **GitHub Actions `macos-latest`**) to sign and deploy to TestFlight / App Store.
