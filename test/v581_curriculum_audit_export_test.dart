import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_audit_export.dart';

void main() {
  test('empty curriculum report is valid and deterministic', () {
    final a = CurriculumAuditExport.encode(nodes: [], links: []);
    final b = CurriculumAuditExport.encode(nodes: [], links: []);
    expect(a, b);
    expect(a, contains('local_curriculum_quality'));
    expect(a, contains('"nodes": 0'));
  });

  test('malformed records never export personal learning progress', () {
    final report = CurriculumAuditExport.encode(nodes: [
      {'id': 'bad', 'studentEmail': 'private@example.invalid'},
    ], links: []);
    expect(report, isNot(contains('private@example.invalid')));
    expect(report, contains('"valid": false'));
  });
}
