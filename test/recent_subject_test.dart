import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/recent_activity.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'c', 'title': 'مجال', 'level': 0, 'parentId': ''},
    {'id': 's', 'title': 'الرياضيات', 'level': 1, 'parentId': 'c'},
    {'id': 'l', 'title': 'الدرس', 'level': 5, 'parentId': 's'},
    {'id': 'x', 'title': 'بلا مادة', 'level': 0, 'parentId': ''},
  ];

  test('subjectFor returns the level-1 ancestor, or null when there is none',
      () {
    expect(RecentActivity.subjectFor('l', nodes), 'الرياضيات');
    expect(RecentActivity.subjectFor('x', nodes), isNull);
    expect(RecentActivity.subjectFor('c', nodes), isNull);
    expect(RecentActivity.subjectFor('missing', nodes), isNull);
  });

  test(
      'activity rows carry subjects, and the subject filter keeps only linked rows',
      () {
    final rows = RecentActivity.build(
      plan: const [],
      progress: [
        {'id': 'l', 'status': 1, 'updatedAt': '2026-11-16T08:00:00'}
      ],
      nodes: nodes,
      assessments: [
        {
          'completedAt': '2026-11-15T07:00:00',
          'total': 2,
          'correct': 1,
          'percent': 50,
          'bySubject': {
            'الرياضيات': {'total': 1, 'correct': 1},
            'الفيزياء': {'total': 1, 'correct': 0}
          },
        },
      ],
    );
    expect(RecentActivity.subjectsIn(rows), ['الرياضيات', 'الفيزياء']);
    expect(RecentActivity.inSubject(rows, 'الرياضيات').length, 2);
    expect(RecentActivity.inSubject(rows, 'الفيزياء').length, 1);
    expect(RecentActivity.inSubject(rows, 'all').length, rows.length);
  });
}
