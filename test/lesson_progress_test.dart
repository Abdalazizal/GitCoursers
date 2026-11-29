import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';

void main() {
  test('progress update preserves unrelated records', () {
    final original = [
      <String, dynamic>{'id': 'a', 'status': 1}
    ];
    final updated =
        LessonProgress.update(original, 'b', 2, now: DateTime.utc(2026, 1, 1));
    expect(original.length, 1);
    expect(updated.length, 2);
    expect(updated.first['status'], 1);
    expect(updated.last['completedAt'], isNotNull);
  });
  test('counts are restricted to known graph nodes', () {
    final nodes = [
      <String, dynamic>{'id': 'a', 'level': 5},
      <String, dynamic>{'id': 'b', 'level': 6},
    ];
    final records = [
      <String, dynamic>{'id': 'a', 'status': 2},
      <String, dynamic>{'id': 'orphan', 'status': 2},
    ];
    expect(LessonProgress.counts(nodes, records)['completed'], 1);
    expect(LessonProgress.counts(nodes, records, level: 5)['total'], 1);
  });
  test('rejects duplicate IDs and invalid statuses', () {
    expect(
        LessonProgress.validate([
          <String, dynamic>{'id': 'a', 'status': 0},
          <String, dynamic>{'id': 'a', 'status': 7},
        ]),
        isNotEmpty);
    expect(() => LessonProgress.update([], 'a', 5), throwsFormatException);
  });
}
