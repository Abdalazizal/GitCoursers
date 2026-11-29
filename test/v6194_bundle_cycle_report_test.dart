import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_cycle_report.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_cycle_timeline.dart';

final sha = List.filled(64, 'a').join();
Map<String, dynamic> report() => {
      'scope': 'academic_media_bundle_cycle_v1',
      'institutionId': 'school01',
      'sourceProject': 'source-project',
      'runId': '12345678-1234-4abc-8abc-123456789abc',
      'approval': sha,
      'startedAt': '2026-11-27T00:00:00.000Z',
      'finishedAt': '2026-11-27T00:01:00.000Z',
      'stage': 'complete',
      'status': 'verified',
      'fingerprint': sha,
      'bundleDigest': sha,
      'records': 8,
      'assets': 1,
      'bytes': 400,
      'remoteWrites': 0,
      'deleted': 0
    };
List<int> bytes(Map m) => utf8.encode(jsonEncode(m));
BundleCycleReport parse(Map m) =>
    BundleCycleReport.parse(bytes(m), 'school01', 'source-project');
void main() {
  test('valid completed report and CSV', () {
    final t = BundleCycleTimeline.parse(
        [bytes(report())], 'school01', 'source-project');
    expect(t.rows.single.records, 8);
    expect(BundleCycleTimeline.csv(t.rows), contains('bundle_digest'));
  });
  test('stage and scope invariants', () {
    expect(
        () => parse({...report(), 'status': 'failed'}), throwsFormatException);
    expect(() => parse({...report(), 'records': 0}), throwsFormatException);
    expect(() => parse({...report(), 'institutionId': 'other'}),
        throwsFormatException);
  });
  test('duplicate identical reports dedupe, conflicting reports reject', () {
    final r = bytes(report());
    expect(
        BundleCycleTimeline.parse([r, r], 'school01', 'source-project')
            .rows
            .length,
        1);
    expect(
        () => BundleCycleTimeline.parse([
              r,
              bytes({...report(), 'bytes': 401})
            ], 'school01', 'source-project'),
        throwsFormatException);
  });
  test('failed early report cannot claim completed archive', () {
    expect(() => parse({...report(), 'stage': 'snapshot', 'status': 'failed'}),
        throwsFormatException);
    final x = {
      ...report(),
      'stage': 'snapshot',
      'status': 'failed',
      'fingerprint': null,
      'bundleDigest': null,
      'records': null,
      'assets': null,
      'bytes': null
    };
    expect(parse(x).records, isNull);
  });
}
