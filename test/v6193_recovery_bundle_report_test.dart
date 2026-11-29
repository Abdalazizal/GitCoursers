import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_report.dart';

Map<String, dynamic> report() => {
      'scope': 'academic_media_bundle_verified_v1',
      'institutionId': 'school_1',
      'sourceProject': 'source-project',
      'fingerprint': List.filled(64, 'a').join(),
      'records': 8,
      'assets': 1,
      'files': 4,
      'bytes': 400,
      'bundleDigest': List.filled(64, 'b').join(),
      'remoteWrites': 0,
      'checkedAt': '2026-11-27T00:00:00.000Z'
    };
RecoveryBundleReport parse(Map<String, dynamic> m) =>
    RecoveryBundleReport.parse(Uint8List.fromList(utf8.encode(jsonEncode(m))),
        'school_1', 'source-project');
void main() {
  test('checks bounded local bundle report', () {
    final r = parse(report());
    expect(r.assets, 1);
    expect(r.files, 4);
    expect(r.checkedAt.isUtc, true);
  });
  test('refuses foreign scope and impossible counts', () {
    expect(() => parse({...report(), 'institutionId': 'school_2'}),
        throwsFormatException);
    expect(() => parse({...report(), 'files': 3}), throwsFormatException);
    expect(() => parse({...report(), 'records': 0}), throwsFormatException);
  });
  test('rejects invalid fingerprints or missing fields', () {
    expect(() => parse({...report(), 'bundleDigest': 'bad'}),
        throwsFormatException);
    expect(
        () => parse(report()..remove('remoteWrites')), throwsFormatException);
  });
}
