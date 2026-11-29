import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/backup_grants/policy_restore_registry.dart';

const now = 1800000000000;
Map<String, dynamic> directoryRow(String uid) => {
      'uid': uid,
      'scope': 'restore_exact_policy_bundle',
      'revision': 1,
      'status': 'active',
      'backupId': 'a' * 64,
      'issuedAtMs': now - 1000,
      'expiresAtMs': now + 600000,
      'resolvedAtMs': null
    };
Map<String, dynamic> directory(List rows) => {
      'scope': 'institution_policy_restore_directory_v1',
      'institutionId': 'school_01',
      'observedAtMs': now,
      'items': rows,
      'nextCursor': null
    };
Map<String, dynamic> event(int revision, String status) => {
      'id': '$revision-$status',
      'revision': revision,
      'event': status,
      'backupId': 'a' * 64,
      'issuedAtMs': now - 1000,
      'expiresAtMs': now + 600000,
      'resolvedAtMs': status == 'issued' ? null : now
    };
Map<String, dynamic> history(List rows) => {
      'scope': 'institution_policy_restore_history_v1',
      'institutionId': 'school_01',
      'uid': 'admin_1',
      'own': true,
      'observedAtMs': now,
      'items': rows,
      'nextCursor': null
    };
void main() {
  test('directory validates sorted scope and excludes approvals', () {
    final r = PolicyRestoreDirectoryPage.parse(
        directory([directoryRow('a'), directoryRow('b')]), 'school_01', null);
    expect(r.items.length, 2);
    expect(r.items.first.status, 'active');
    expect(
        () => PolicyRestoreDirectoryPage.parse(
            directory([directoryRow('b'), directoryRow('a')]),
            'school_01',
            null),
        throwsFormatException);
    expect(
        () => PolicyRestoreDirectoryPage.parse(
            directory([directoryRow('a')..['approval'] = 'x']),
            'school_01',
            null),
        throwsFormatException);
  });
  test('directory observed status must match dates', () {
    expect(
        () => PolicyRestoreDirectoryPage.parse(
            directory([directoryRow('a')..['status'] = 'expired']),
            'school_01',
            null),
        throwsFormatException);
  });
  test(
      'own history verifies numeric revision order and cannot expose root reason',
      () {
    final r = PolicyRestoreHistoryPage.parse(
        history(
            [event(10, 'issued'), event(10, 'consumed'), event(9, 'issued')]),
        'school_01',
        'admin_1',
        true,
        null);
    expect(r.items.length, 3);
    expect(r.items[1].reason, isNull);
    expect(
        () => PolicyRestoreHistoryPage.parse(
            history([event(1, 'issued')..['reason'] = 'secret reason']),
            'school_01',
            'admin_1',
            true,
            null),
        throwsFormatException);
  });
  test('consumed event requires a valid resolved time', () {
    expect(
        () => PolicyRestoreHistoryPage.parse(
            history([event(1, 'consumed')..['resolvedAtMs'] = now + 600000]),
            'school_01',
            'admin_1',
            true,
            null),
        throwsFormatException);
  });
  test('foreign history is rejected', () {
    expect(
        () => PolicyRestoreHistoryPage.parse(
            history([]), 'school_01', 'other', true, null),
        throwsFormatException);
  });
}
