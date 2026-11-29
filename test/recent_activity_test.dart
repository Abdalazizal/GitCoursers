import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/recent_activity.dart';

void main() {
  test('builds events only from records with a real timestamp, newest first',
      () {
    final rows = RecentActivity.build(
      plan: [
        {
          'title': 'مراجعة',
          'done': true,
          'completedAt': '2026-11-15T09:00:00.000'
        },
        {'title': 'بلا توقيت', 'done': true},
      ],
      progress: [
        {'id': 'n1', 'status': 2, 'completedAt': '2026-11-16T08:00:00.000'},
        {'id': 'n2', 'status': 0, 'updatedAt': '2026-11-16T10:00:00.000'},
      ],
      nodes: [
        {'id': 'n1', 'title': 'الفصل الأول'},
        {'id': 'n2', 'title': 'الفصل الثاني'},
      ],
      assessments: [
        {
          'completedAt': '2026-11-14T07:00:00.000',
          'total': 4,
          'correct': 3,
          'percent': 75
        },
      ],
    );
    expect(
        rows.map((r) => r['kind']).toList(), ['lesson', 'task', 'assessment']);
    expect(rows.first['title'], 'الفصل الأول');
    expect(rows.first['source'], 'سجل التقدم');
    expect(rows.last['detail'], '75% (3 من 4)');
  });

  test('a not-started lesson is not an activity; limit is applied', () {
    final rows = RecentActivity.build(
      plan: const [],
      progress: [
        {'id': 'a', 'status': 0, 'updatedAt': '2026-11-16T08:00:00.000'},
        {'id': 'b', 'status': 1, 'updatedAt': '2026-11-16T09:00:00.000'},
        {'id': 'c', 'status': 1, 'updatedAt': '2026-11-16T10:00:00.000'},
      ],
      nodes: const [],
      assessments: const [],
      limit: 1,
    );
    expect(rows.length, 1);
    expect(rows.single['title'], 'عنصر دراسي');
    expect(rows.single['detail'], 'قيد الدراسة');
  });
}
