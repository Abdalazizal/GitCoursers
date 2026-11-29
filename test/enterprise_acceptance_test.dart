import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/delivery/acceptance_record.dart';

void main() {
  test('completion requires successful test and all evidence fields', () {
    expect(
        AcceptanceRecord.validate([
          {'id': 'r1', 'status': 'مكتمل'}
        ]),
        isNotEmpty);
    final r = <String, dynamic>{
      'id': 'r1',
      'status': 'مكتمل',
      'result': 'ناجح',
      'evidence': 'ci://run/1',
      'command': 'flutter test: exit 0',
      'environment': 'Flutter 3.35.7 / Linux',
      'reviewer': 'Reviewer',
      'files': 'lib/main.dart'
    };
    expect(AcceptanceRecord.validate([r]), isEmpty);
    expect(
        AcceptanceRecord.validate([
          {...r, 'result': 'فاشل'}
        ]),
        isNotEmpty);
  });
  test('non-completed work does not invent test evidence', () {
    expect(
        AcceptanceRecord.validate([
          {'id': 'r1', 'status': 'قيد التنفيذ'}
        ]),
        isEmpty);
  });
  test('duplicate identifiers and reversed deadlines are rejected', () {
    expect(
        AcceptanceRecord.validate([
          {'id': 'r1', 'status': 'متوقف'},
          {'id': 'r1', 'status': 'متوقف'}
        ]),
        isNotEmpty);
    expect(
        AcceptanceRecord.validate([
          {
            'id': 'r1',
            'status': 'قيد التنفيذ',
            'start': '2026-11-20',
            'due': '2026-11-15'
          }
        ]),
        isNotEmpty);
  });
}
