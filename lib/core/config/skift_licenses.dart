import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Release builds can identify the exact source archive alongside the binary.
const skiftSourceUrl = String.fromEnvironment(
  'SKIFT_SOURCE_URL',
  defaultValue: 'https://github.com/SkiftDev/Skift',
);

/// Loaded only when the user opens the platform license page.
Stream<LicenseEntry> skiftLicenses() async* {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final paths = manifest.listAssets().where(
        (path) =>
            path.startsWith('assets/licenses/') ||
            (path.startsWith('assets/fonts/') && path.endsWith('/OFL.txt')),
      );
  for (final path in ['NOTICE', 'THIRD_PARTY_NOTICES.md', ...paths]) {
    final text = await rootBundle.loadString(path, cache: false);
    final name = switch (path) {
      'NOTICE' || 'assets/licenses/GPL-3.0.txt' => 'Skift',
      'THIRD_PARTY_NOTICES.md' => 'Skift third-party notices',
      _ when path.endsWith('/OFL.txt') => path.split('/')[2],
      _ => path.split('/').last.replaceFirst(RegExp(r'\.(txt|md)$'), ''),
    };
    yield LicenseEntryWithLineBreaks([name], text);
  }
}
