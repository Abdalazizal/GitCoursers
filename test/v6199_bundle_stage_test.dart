import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_stage_report.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_migration_report.dart';
import 'v6198_bundle_plan_test.dart' as f;

void main() {
  final plan = BundleMigrationReport.parse(
      f.signed(f.migration()), 'inst', 'source-demo', 'target-demo');
  Map<String, dynamic> report() => {
        'scope': 'academic_media_bundle_staged_v1',
        'institutionId': 'inst',
        'sourceProject': 'source-demo',
        'targetProject': 'target-demo',
        'migrationDigest': plan.digest,
        'sourceDigest': plan.sourceDigest,
        'targetDigest': plan.targetDigest,
        'approval': f.hash('a'),
        'mergedFingerprint': f.hash('b'),
        'bundleDigest': f.hash('c'),
        'records': 1,
        'assets': 0,
        'bytes': 100,
        'productionApproved': false,
        'remoteWrites': 0,
        'deleted': 0
      };
  test('matches the imported offline migration plan', () {
    expect(
        BundleStageReport.parse(
                f.signed(report()), 'inst', 'source-demo', 'target-demo')
            .matches(plan),
        isTrue);
  });
  test('rejects production permission and impossible asset count', () {
    for (final invalid in [
      report()..['productionApproved'] = true,
      report()..['assets'] = 2
    ]) {
      expect(
          () => BundleStageReport.parse(
              f.signed(invalid), 'inst', 'source-demo', 'target-demo'),
          throwsFormatException);
    }
  });
  test('valid report for another plan does not match', () {
    expect(
        BundleStageReport.parse(
                f.signed(report()..['migrationDigest'] = f.hash('d')),
                'inst',
                'source-demo',
                'target-demo')
            .matches(plan),
        isFalse);
  });
}
