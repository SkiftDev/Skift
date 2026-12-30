import 'package:device_preview/device_preview.dart';
import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/config/skift_licenses.dart';

/// Real-time UI Preview entry point for embedded IDE preview (Simple Browser
/// inside VS Code / Antigravity IDE at http://127.0.0.1:8090).
///
/// Uses `DevicePreviewStorage.none()` so sandboxed IDE iframes never block
/// or throw SecurityError on `window.localStorage`.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(skiftLicenses);
  runApp(
    DevicePreview(
      enabled: true,
      storage: DevicePreviewStorage.none(),
      defaultDevice: Devices.ios.iPhone16ProMax,
      devices: [
        Devices.ios.iPhone16ProMax,
        Devices.ios.iPhone16Pro,
        Devices.ios.iPhone13,
        Devices.android.googlePixel9ProXL,
        Devices.android.googlePixel9,
        Devices.android.samsungGalaxyS25,
      ],
      builder: (_) => const ProviderScope(
        child: SkiftApp(
          localeResolver: DevicePreview.locale,
          appBuilderWrapper: DevicePreview.appBuilder,
        ),
      ),
    ),
  );
}
