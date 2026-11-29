import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';

void main() {
  final start = DateTime(2026, 11, 13, 10);
  final item = <String, dynamic>{
    'id': 'a',
    'title': 'مراجعة الفيزياء',
    'subject': 'فيزياء',
    'startsAt': start.toIso8601String(),
    'durationMinutes': 45,
    'priority': 'high',
    'done': false,
  };
  test('rejects invalid duration and missing title', () {
    expect(StudyPlanner.validSession(item), isTrue);
    expect(StudyPlanner.validSession({...item, 'durationMinutes': 0}), isFalse);
    expect(StudyPlanner.validSession({...item, 'title': ''}), isFalse);
  });
  test('reminds only inside configured window', () {
    expect(
        StudyPlanner.reminders(
            [item], start.subtract(const Duration(minutes: 16))),
        isEmpty);
    expect(
        StudyPlanner.reminders(
            [item], start.subtract(const Duration(minutes: 15))),
        hasLength(1));
    expect(
        StudyPlanner.reminders([item], start.add(const Duration(minutes: 46))),
        isEmpty);
    expect(StudyPlanner.reminders([item], start, enabled: false), isEmpty);
    expect(
        StudyPlanner.reminders([
          {...item, 'done': true}
        ], start),
        isEmpty);
  });
  test('upcoming sessions sorted chronologically', () {
    final later = {
      ...item,
      'id': 'b',
      'startsAt': start.add(const Duration(days: 1)).toIso8601String()
    };
    final result = StudyPlanner.upcoming(
        [later, item], start.subtract(const Duration(minutes: 1)));
    expect(result.map((e) => e['id']), ['a', 'b']);
  });
}
