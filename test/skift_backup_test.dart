import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/local/local_backup_service.dart';

void main() {
  test('Previous backups migrate only eligible keys after validation', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final backup = LocalBackupService.encodeEntries({
      'larrbi_liked_tracks_v1': 'favorites',
      'larrbi_auth_session_v1': 'private',
    }).replaceFirst('skift_local_backup', 'larrbi_local_backup');
    await expectLater(
      LocalBackupService.restoreFromJsonString(
        backup.replaceFirst('favorites', 'changed'),
        prefs: prefs,
      ),
      throwsA(isA<LocalBackupFormatException>()),
    );
    expect(prefs.getKeys(), isEmpty);
    await LocalBackupService.restoreFromJsonString(backup, prefs: prefs);
    expect(prefs.getKeys(), {'skift_liked_tracks_v1'});
    expect(prefs.getString('skift_liked_tracks_v1'), 'favorites');
  });
}
