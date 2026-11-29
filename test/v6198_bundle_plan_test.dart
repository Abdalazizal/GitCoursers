import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_migration_report.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_retention_report.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_plan_digest.dart';

String hash(String c) => List.filled(64, c).join();
List<int> signed(Map<String, dynamic> m) => utf8.encode(jsonEncode({
      ...m,
      'planDigest':
          sha256.convert(utf8.encode(BundlePlanDigest.canonical(m))).toString()
    }));
Map<String, int> counts([int add = 0]) =>
    {'add': add, 'match': 0, 'conflict': 0, 'retain': 0};
Map<String, dynamic> migration() => {
      'scope': 'academic_media_bundle_migration_preview_v1',
      'institutionId': 'inst',
      'sourceProject': 'source-demo',
      'targetProject': 'target-demo',
      'sourceDigest': hash('a'),
      'targetDigest': hash('b'),
      'sourceFingerprint': hash('c'),
      'targetFingerprint': hash('d'),
      'records': counts(1),
      'sections': {
        for (final k in BundleMigrationReport.sectionLabels.keys)
          k: counts(k == 'catalog' ? 1 : 0)
      },
      'media': counts(),
      'dependencies': {
        'valid': true,
        'issues': 0,
        'blocked': 0,
        'waves': 1,
        'mediaConsistent': true,
        'ready': true
      },
      'readyForOfflineReview': true,
      'productionApproved': false,
      'remoteWrites': 0,
      'deleted': 0
    };
Map<String, dynamic> retention() => {
      'scope': 'academic_media_bundle_retention_preview_v1',
      'institutionId': 'inst',
      'sourceProject': 'source-demo',
      'checkedAt': '2026-11-27T00:00:00.000Z',
      'policy': {'minDistinct': 2, 'minRuns': 2, 'minDays': 30},
      'catalogRuns': 0,
      'matched': 0,
      'unmatched': 0,
      'invalidReports': 0,
      'distinct': 0,
      'reasons': ['empty'],
      'rows': [],
      'reviewCandidates': 0,
      'hold': true,
      'datesAuthenticated': false,
      'remoteWrites': 0,
      'deleted': 0
    };
void main() {
  test('migration review scope only', () {
    final r = BundleMigrationReport.parse(
        signed(migration()), 'inst', 'source-demo', 'target-demo');
    expect(r.records.add, 1);
    expect(r.ready, isTrue);
    expect(r.csv(), contains('all_records'));
  });
  test('migration rejects altered totals even with recomputed digest', () {
    expect(
        () => BundleMigrationReport.parse(
            signed(migration()..['records'] = counts(2)),
            'inst',
            'source-demo',
            'target-demo'),
        throwsFormatException);
  });
  test('migration rejects production approval', () {
    expect(
        () => BundleMigrationReport.parse(
            signed(migration()..['productionApproved'] = true),
            'inst',
            'source-demo',
            'target-demo'),
        throwsFormatException);
  });
  test('empty retention is hold', () {
    final r =
        BundleRetentionReport.parse(signed(retention()), 'inst', 'source-demo');
    expect(r.hold, isTrue);
    expect(r.candidates, 0);
  });
  test('retention rejects unprotected empty inventory', () {
    expect(
        () => BundleRetentionReport.parse(
            signed(retention()
              ..['reasons'] = []
              ..['hold'] = false),
            'inst',
            'source-demo'),
        throwsFormatException);
  });
  test('report checksum alteration rejected', () {
    final m = jsonDecode(utf8.decode(signed(retention()))) as Map;
    m['planDigest'] = hash('e');
    expect(
        () => BundleRetentionReport.parse(
            utf8.encode(jsonEncode(m)), 'inst', 'source-demo'),
        throwsFormatException);
  });
}
