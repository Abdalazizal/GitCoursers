import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';

void main() {
  Map<String, dynamic> task() => {
        'id': 'task-1',
        'nodeId': 'manual',
        'title': 'مراجعة',
        'date': '2026-11-19',
        'minutes': 25,
        'durationSeconds': 1500,
        'done': false,
      };

  test('legacy tasks without priority or notes remain valid', () {
    expect(StudyPlan.validate([task()]), isEmpty);
  });
  test('new task metadata is accepted', () {
    final record = task()
      ..addAll({'priority': 'urgent', 'notes': 'راجع الملخص'});
    expect(StudyPlan.validate([record]), isEmpty);
  });
  test('unknown priority is rejected', () {
    final record = task()..['priority'] = 'critical';
    expect(StudyPlan.validate([record]), contains('أولوية مهمة غير صالحة'));
  });
  test('non-text notes are rejected', () {
    final record = task()..['notes'] = 42;
    expect(StudyPlan.validate([record]), contains('ملاحظات مهمة غير صالحة'));
  });
  test('overlong notes are rejected', () {
    final record = task()..['notes'] = 'x' * 1001;
    expect(StudyPlan.validate([record]), contains('ملاحظات مهمة غير صالحة'));
  });
}
