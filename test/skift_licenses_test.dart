import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/config/skift_licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Skift provides its license and the bundled third-party notices',
      () async {
    final entries = await skiftLicenses().toList();
    final names = entries.expand((entry) => entry.packages).toSet();
    expect(
        names,
        containsAll([
          'Skift',
          'Skift third-party notices',
          'LGPL-3.0',
          'LGPL-2.1',
          'Three.js-MIT',
          'urbanist',
          'ndot',
          'bricolagegrotesque',
          'plusjakartasans',
        ]));
    final terms = entries
        .where((entry) => entry.packages.contains('Skift'))
        .expand((entry) => entry.paragraphs)
        .map((p) => p.text)
        .join(' ');
    expect(terms, contains('GPL-3.0-only'));
    expect(terms, contains('GNU GENERAL PUBLIC LICENSE'));
  });
}
