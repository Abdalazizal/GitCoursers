import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_audit_report.dart';

final sha = List.filled(64, 'a').join();
Map<String, dynamic> verified() => {
      'status': 'verified',
      'bundleDigest': sha,
      'fingerprint': sha,
      'records': 8,
      'assets': 1,
      'bytes': 400
    };
Map<String, dynamic> report() => {
      'scope': 'academic_media_bundle_pair_audit_v1',
      'institutionId': 'school01',
      'sourceProject': 'source-project',
      'rows': [
        {
          'runId': '12345678-1234-4abc-8abc-123456789abc',
          'primary': verified(),
          'replica': {'status': 'missing'},
          'status': 'primary_only'
        }
      ],
      'counts': {
        'matched': 0,
        'different': 0,
        'primary_only': 1,
        'replica_only': 0,
        'missing': 0,
        'review': 0
      },
      'reviewRequired': true,
      'deleted': 0,
      'remoteWrites': 0,
      'checkedAt': '2026-11-27T00:00:00.000Z'
    };
BundleAuditReport parse(Map m) => BundleAuditReport.parse(
    utf8.encode(jsonEncode(m)), 'school01', 'source-project');
void main() {
  test('audit verifies report consistency and can filter', () {
    final r = parse(report());
    expect(r.count('primary_only'), 1);
    expect(r.filter('matched', ''), isEmpty);
    expect(BundleAuditReport.csv(r.rows), contains('primary_only'));
  });
  test('rejects altered summary', () {
    expect(() => parse({...report(), 'reviewRequired': false}),
        throwsFormatException);
    final d = report();
    d['counts']['primary_only'] = 0;
    expect(() => parse(d), throwsFormatException);
  });
  test('unverified side must not claim fingerprint', () {
    final d = report();
    d['rows'][0]['replica'] = {'status': 'missing', 'bundleDigest': sha};
    expect(() => parse(d), throwsFormatException);
  });
}
