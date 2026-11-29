import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/enterprise_cycle_report.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/enterprise_cycle_audit_report.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/enterprise_cycle_timeline.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_plan_digest.dart';

const id = '11111111-1111-4111-8111-111111111111',
    academicId = '22222222-2222-4222-8222-222222222222',
    start = '2026-01-01T00:00:00.000Z',
    end = '2026-01-01T00:01:00.000Z';
Map<String, dynamic> cycle() => {
      'scope': 'institution_enterprise_cycle_v1',
      'institutionId': 'school_01',
      'sourceProject': 'shca-source',
      'runId': id,
      'approval': 'a' * 64,
      'startedAt': start,
      'finishedAt': end,
      'stage': 'complete',
      'status': 'verified',
      'academic': {
        'runId': academicId,
        'bundleDigest': 'b' * 64,
        'fingerprint': 'c' * 64,
        'records': 2,
        'assets': 1,
        'bytes': 100
      },
      'policy': {
        'fingerprint': 'd' * 64,
        'digest': 'e' * 64,
        'records': 3,
        'bytes': 500
      },
      'remoteWrites': 0,
      'deleted': 0
    };
List<int> pack(Map<String, dynamic> r) => utf8.encode(jsonEncode({
      ...r,
      'planDigest':
          sha256.convert(utf8.encode(BundlePlanDigest.canonical(r))).toString()
    }));
Map<String, dynamic> audit(String digest) => {
      'scope': 'institution_enterprise_cycle_audit_v1',
      'institutionId': 'school_01',
      'sourceProject': 'shca-source',
      'runId': id,
      'cycleDigest': digest,
      'checkedAt': end,
      'primary': {'academic': 'verified', 'policy': 'verified'},
      'replica': {'academic': 'verified', 'policy': 'verified'},
      'matches': true,
      'remoteWrites': 0,
      'deleted': 0
    };
void main() {
  test('verified report validates all scopes and stage results', () {
    final r =
        EnterpriseCycleReport.parse(pack(cycle()), 'school_01', 'shca-source');
    expect(r.academic!.assets, 1);
    expect(r.policy!.records, 3);
  });
  test('failure cannot contain future stage results', () {
    expect(
        () => EnterpriseCycleReport.parse(
            pack(cycle()
              ..['stage'] = 'policy'
              ..['status'] = 'failed'),
            'school_01',
            'shca-source'),
        throwsFormatException);
  });
  test('timeline deduplicates exact reports and rejects conflicting run', () {
    final a = pack(cycle());
    expect(
        EnterpriseCycleTimeline.parse([a, a], 'school_01', 'shca-source')
            .rows
            .length,
        1);
    expect(
        () => EnterpriseCycleTimeline.parse(
            [a, pack(cycle()..['finishedAt'] = '2026-01-01T00:02:00.000Z')],
            'school_01',
            'shca-source'),
        throwsFormatException);
  });
  test('audit linked to matching cycle digest and current stage', () {
    final c = EnterpriseCycleReport.parse(
            pack(cycle()), 'school_01', 'shca-source'),
        a = EnterpriseCycleAuditReport.parse(
            pack(audit(c.planDigest)), 'school_01', 'shca-source');
    expect(a.matchesCycle(c), true);
    expect(a.matches, true);
  });
  test('audit consistency checks both copies', () {
    final c = EnterpriseCycleReport.parse(
            pack(cycle()), 'school_01', 'shca-source'),
        r = audit(c.planDigest);
    r['replica'] = {'academic': 'verified', 'policy': 'missing'};
    expect(
        () => EnterpriseCycleAuditReport.parse(
            pack(r), 'school_01', 'shca-source'),
        throwsFormatException);
    r['matches'] = false;
    expect(
        EnterpriseCycleAuditReport.parse(pack(r), 'school_01', 'shca-source')
            .matches,
        false);
  });
}
