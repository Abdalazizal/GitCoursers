import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_reports.dart';

void main() {
  test('completed one-off sessions count in the selected period', () {
    final sessions = <Map<String, dynamic>>[
      {
        'id': 'a',
        'title': 'رياضيات',
        'startsAt': '2026-11-10T10:00:00',
        'durationMinutes': 60,
        'priority': 'normal',
        'done': true
      },
      {
        'id': 'b',
        'title': 'علوم',
        'startsAt': '2026-11-11T10:00:00',
        'durationMinutes': 60,
        'priority': 'normal',
        'done': false
      },
    ];
    final report = StudyReports.calendar(
        sessions, DateTime(2026, 11, 10), DateTime(2026, 11, 12));
    expect(report['completed'], 1);
    expect(report['pending'], 1);
    expect(report['scheduled'], 2);
  });

  test('CSV escapes values and preserves UTF-8 BOM', () {
    final csv = StudyReports.csv(
        from: DateTime(2026),
        until: DateTime(2026, 2),
        calendar: {'scheduled': 3, 'completed': 2},
        dueReviews: 1,
        pendingGoals: 0);
    expect(csv.startsWith('\uFEFF'), isTrue);
    expect(csv, contains('"sessions_completed","2"'));
  });
}
