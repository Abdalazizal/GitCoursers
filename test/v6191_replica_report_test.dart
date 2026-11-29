import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_replica/replica_report.dart';

void main() {
  final hash = List.filled(64, 'a').join();
  final row = {
    'name': 'academic-2026-01-01-$hash.shcaenc',
    'fingerprint': hash,
    'sha256': hash,
    'bytes': 123,
    'state': 'identical'
  };
  final report = {
    'scope': 'academic_archive_replica_preview',
    'institutionId': 'school1',
    'sourceProject': 'source-project',
    'approval': hash,
    'entries': [row],
    'bytes': 123,
    'deleted': 0
  };
  ReplicaReport parse(Map<String, dynamic> r) => ReplicaReport.parse(
      utf8.encode(jsonEncode(r)), 'school1', 'source-project');
  test('report validates totals and scope', () {
    final r = parse(report);
    expect(r.identical, 1);
    expect(r.bytes, 123);
    expect(() => parse({...report, 'bytes': 124}), throwsFormatException);
    expect(() => parse({...report, 'institutionId': 'school2'}),
        throwsFormatException);
  });
  test('report rejects duplicate filenames and path traversal', () {
    expect(
        () => parse({
              ...report,
              'entries': [row, row],
              'bytes': 246
            }),
        throwsFormatException);
    expect(
        () => parse({
              ...report,
              'entries': [
                {...row, 'name': '../${row['name']}'}
              ]
            }),
        throwsFormatException);
  });
}
