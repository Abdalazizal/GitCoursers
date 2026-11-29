import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'a', 'title': 'درس أ', 'level': 5, 'parentId': ''},
    {'id': 'b', 'title': 'درس ب', 'level': 5, 'parentId': ''},
    {'id': 'c', 'title': 'نشاط', 'level': 6, 'parentId': ''},
  ];
  test('allocates within daily capacity and skips completed items', () {
    final progress = <Map<String, dynamic>>[
      {'id': 'b', 'status': 2}
    ];
    final result = StudyPlan.generate(nodes, progress,
        start: DateTime(2026, 11, 13), days: 2, dailyMinutes: 30);
    expect(result.length, 2);
    expect(result[0]['date'], '2026-11-13');
    expect(result[1]['date'], '2026-11-14');
    expect(result.any((r) => r['nodeId'] == 'b'), false);
    expect(StudyPlan.validate(result), isEmpty);
  });
  test('rejects impossible calendar dates instead of normalizing them', () {
    final row =
        StudyPlan.generate(nodes, [], start: DateTime(2026, 11, 13)).first;
    expect(
        StudyPlan.validate([
          {...row, 'date': '2026-02-31'}
        ]),
        isNotEmpty);
    expect(
        StudyPlan.validate([
          {...row, 'date': '2026-00-10'}
        ]),
        isNotEmpty);
    expect(
        StudyPlan.validate([
          {...row, 'date': '2024-02-29'}
        ]),
        isEmpty);
    expect(StudyPlan.parseDateOnly('2025-02-29'), isNull);
  });
  test('rejects invalid planning settings and duplicate records', () {
    expect(() => StudyPlan.generate(nodes, [], start: DateTime.now(), days: 0),
        throwsFormatException);
    final row =
        StudyPlan.generate(nodes, [], start: DateTime(2026, 11, 13)).first;
    expect(StudyPlan.validate([row, row]), isNotEmpty);
  });
  test(
      'rejects out-of-range minutes, empty node ids and non-boolean done flags',
      () {
    final generated =
        StudyPlan.generate(nodes, [], start: DateTime(2026, 11, 13)).first;
    // Legacy minute-only rows: bounds are 1..480 minutes inclusive. Generated
    // rows also carry durationSeconds, which must agree with minutes.
    final row = {...generated}..remove('durationSeconds');
    expect(
        StudyPlan.validate([
          {...generated, 'minutes': 0}
        ]),
        ['مدة غير صالحة', 'مدة الثواني غير صالحة']);
    expect(
        StudyPlan.validate([
          {...row, 'minutes': 0}
        ]),
        ['مدة غير صالحة']);
    expect(
        StudyPlan.validate([
          {...row, 'minutes': 481}
        ]),
        ['مدة غير صالحة']);
    expect(
        StudyPlan.validate([
          {...row, 'minutes': 5}
        ]),
        isEmpty);
    expect(
        StudyPlan.validate([
          {...row, 'minutes': 480}
        ]),
        isEmpty);
    expect(
        StudyPlan.validate([
          {...row, 'nodeId': ''}
        ]),
        ['عنصر تعليمي غير صالح']);
    expect(
        StudyPlan.validate([
          {...row, 'done': 'yes'}
        ]),
        ['حالة إنجاز غير صالحة']);
  });
}
