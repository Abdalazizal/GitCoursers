import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/backup_grants/grant_registry.dart';
import 'package:smart_horizons_academy/core/administration/backup_grants/grant_history.dart';

void main() {
  const now = 1800000000000;
  Map<String, dynamic> row(String uid) => {
        'uid': uid,
        'revision': 1,
        'status': 'active',
        'issuedAtMs': now,
        'expiresAtMs': now + 86400000
      };
  Map<String, dynamic> page(List<Map> rows) => {
        'scope': 'backup_write_grant_directory',
        'institutionId': 'school_01',
        'observedAtMs': now,
        'items': rows,
        'nextCursor': null
      };
  test('directory rejects duplicates, stale ordering and scope mismatch', () {
    expect(
        BackupGrantPage.parse(page([row('a'), row('b')]), 'school_01', null)
            .rows
            .length,
        2);
    expect(
        () => BackupGrantPage.parse(
            page([row('a'), row('a')]), 'school_01', null),
        throwsFormatException);
    expect(() => BackupGrantPage.parse(page([row('a')]), 'school_02', null),
        throwsFormatException);
    expect(() => BackupGrantPage.parse(page([row('a')]), 'school_01', 'b'),
        throwsFormatException);
  });
  test('own status cannot be used for a different account', () {
    final data = {
      'scope': 'own_backup_write_grant',
      'institutionId': 'school_01',
      'uid': 'a',
      'observedAtMs': now,
      'status': 'missing',
      'revision': 0,
      'expiresAtMs': null
    };
    expect(OwnBackupGrant.parse(data, 'school_01', 'a').status, 'missing');
    expect(() => OwnBackupGrant.parse(data, 'school_01', 'b'),
        throwsFormatException);
  });
  test('history rejects missing revisions and cross page revision changes', () {
    final p = {
      'scope': 'backup_write_grant_history',
      'institutionId': 'school_01',
      'uid': 'a',
      'currentRevision': 1,
      'items': [],
      'nextCursor': null
    };
    expect(() => BackupGrantHistoryPage.parse(p, 'school_01', 'a'),
        throwsFormatException);
    expect(
        () => BackupGrantHistoryPage.parse(p, 'school_01', 'a',
            expectedCurrent: 2),
        throwsFormatException);
  });
}
