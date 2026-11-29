import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_cycle/cycle_report.dart';

Map<String, dynamic> fixture() {
  final fp = List.filled(64, 'a').join();
  final inventory = {
    'verified': 1,
    'unverified': 0,
    'distinctFingerprints': 1,
    'reviewCandidates': 0,
    'hold': true,
    'verifiedDays': 1,
    'newestNamedDay': '2026-06-01'
  };
  return {
    'scope': 'academic_recovery_cycle_v1',
    'institutionId': 'school',
    'sourceProject': 'source-project',
    'runId': '12345678-abcd-4abc-8abc-123456789abc',
    'approval': fp,
    'startedAt': '2026-06-01T12:00:00.000Z',
    'finishedAt': '2026-06-01T12:01:00.000Z',
    'status': 'review_required',
    'stage': 'complete',
    'archive': {
      'file': 'academic-2026-06-01-$fp.shcaenc',
      'fingerprint': fp,
      'records': 5,
      'status': 'created_verified'
    },
    'replica': {'sha256': fp, 'bytes': 1000, 'status': 'created'},
    'primaryInventory': inventory,
    'replicaInventory': Map.of(inventory),
    'coverage': {
      'primaryOnlyFiles': 0,
      'replicaOnlyFiles': 0,
      'primaryOnlyFingerprints': 0,
      'replicaOnlyFingerprints': 0,
      'matchingFiles': 1
    },
    'deleted': 0
  };
}

RecoveryCycleReport parse(Map<String, dynamic> m) => RecoveryCycleReport.parse(
    utf8.encode(jsonEncode(m)), 'school', 'source-project');
void main() {
  test('verified archive with policy hold is a valid review report', () {
    final r = parse(fixture());
    expect(r.status, 'review_required');
    expect(r.archive!.records, 5);
    expect(r.primary!.hold, true);
    expect(r.coverage!.matchingFiles, 1);
  });
  test('failed replica retains primary report without inventing later stages',
      () {
    final m = fixture()
      ..addAll({
        'status': 'failed',
        'stage': 'replica',
        'replica': null,
        'primaryInventory': null,
        'replicaInventory': null,
        'coverage': null
      });
    final r = parse(m);
    expect(r.archive, isNotNull);
    expect(r.replica, isNull);
  });
  test('scope mismatch, false success and forged totals rejected', () {
    expect(() => parse(fixture()..['institutionId'] = 'other'),
        throwsFormatException);
    expect(
        () => parse(fixture()..['status'] = 'verified'), throwsFormatException);
    final m = fixture();
    (m['coverage'] as Map)['matchingFiles'] = 2;
    expect(() => parse(m), throwsFormatException);
  });
  test('rejects reports claiming deletion, invalid dates and oversized data',
      () {
    expect(() => parse(fixture()..['deleted'] = 1), throwsFormatException);
    expect(() => parse(fixture()..['startedAt'] = '2026-02-31T12:00:00.000Z'),
        throwsFormatException);
    expect(
        () => RecoveryCycleReport.parse(
            List.filled(65537, 0), 'school', 'source-project'),
        throwsFormatException);
  });
}
