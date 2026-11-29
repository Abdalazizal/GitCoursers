import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/backup_grants/policy_restore_delegation.dart';

void main() {
  Map<String, dynamic> row() => {
        'scope': 'restore_exact_policy_bundle',
        'status': 'active',
        'revision': 1,
        'backupId': 'a' * 64,
        'approval': 'b' * 64,
        'expiresAtMs': 1800000000000,
        'resolvedAtMs': null
      };
  test('strict grant with exact execution payload', () {
    final g = PolicyRestoreDelegation.parse(row());
    expect(g.execution('school_01'), {
      'institutionId': 'school_01',
      'expectedRevision': 1,
      'approval': 'b' * 64
    });
  });
  test('consumed cannot execute again from UI', () {
    final g = PolicyRestoreDelegation.parse(
        {...row(), 'status': 'consumed', 'resolvedAtMs': 1799999999999});
    expect(() => g.execution('school_01'), throwsStateError);
  });
  test('malformed approval and inconsistent state are rejected', () {
    expect(() => PolicyRestoreDelegation.parse({...row(), 'approval': 'bad'}),
        throwsFormatException);
    expect(() => PolicyRestoreDelegation.parse({...row(), 'status': 'missing'}),
        throwsFormatException);
    expect(
        () => PolicyRestoreDelegation.parse(
            {...row(), 'status': 'consumed', 'resolvedAtMs': 1800000000000}),
        throwsFormatException);
  });
}
