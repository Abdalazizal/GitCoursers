import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_rehearsal_report.dart';

void main() {
  final common = {
    'institutionId': 'school',
    'sourceProject': 'source-project',
    'targetProject': 'demo-shca-rehearsal',
    'bundleDigest': List.filled(64, 'a').join(),
    'fingerprint': List.filled(64, 'b').join(),
    'approval': List.filled(64, 'c').join(),
    'records': 8,
    'assets': 1,
    'plaintextLocalMedia': true,
    'productionWrites': 0
  };
  final plan = {
    ...common,
    'scope': 'academic_media_bundle_rehearsal_preview_v1',
    'batches': 1,
    'issues': 0,
    'blocked': 0,
    'invalidValues': 0,
    'ready': true
  };
  final result = {
    ...common,
    'scope': 'academic_media_bundle_rehearsal_result_v1',
    'verifiedRecords': 8,
    'verifiedAssets': 1,
    'completedBatches': 1,
    'totalBatches': 1,
    'mediaStatus': 'verified',
    'databaseStatus': 'verified',
    'matches': true
  };
  BundleRehearsalReport parse(Map value) => BundleRehearsalReport.parse(
      utf8.encode(jsonEncode(value)),
      'school',
      'source-project',
      'demo-shca-rehearsal');
  test('report matches approval and verified counts', () {
    expect(parse(result).matchesPlan(parse(plan)), true);
    expect(parse(result).verified, true);
  });
  test('wrong approval cannot match plan', () {
    expect(
        parse({...result, 'approval': List.filled(64, 'd').join()})
            .matchesPlan(parse(plan)),
        false);
  });
  test('production writes and wrong institution rejected', () {
    expect(
        () => parse({...result, 'productionWrites': 1}), throwsFormatException);
    expect(() => parse({...result, 'institutionId': 'other'}),
        throwsFormatException);
  });
  test('false verified counts rejected', () {
    expect(
        () => parse({...result, 'verifiedAssets': 0}), throwsFormatException);
  });
  test('incomplete report can be inspected but not verified', () {
    expect(
        parse({
          ...result,
          'mediaStatus': 'in_progress',
          'verifiedAssets': 0,
          'matches': false
        }).verified,
        false);
  });
}
