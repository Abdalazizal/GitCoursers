import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/progress_dashboard.dart';

void main() {
  test('aggregates subject scores across assessments', () {
    final scores = ProgressDashboard.subjectPerformance([
      {
        'bySubject': {
          'رياضيات': {'total': 2, 'correct': 1}
        }
      },
      {
        'bySubject': {
          'رياضيات': {'total': 2, 'correct': 2}
        }
      },
    ]);
    expect(scores['رياضيات'], 75);
  });
  test('alerts for due tasks but not future goals', () {
    final alerts = ProgressDashboard.alerts(
        questions: [],
        states: [],
        now: DateTime(2026, 11, 12),
        tasks: [
          {'field0': 'واجب', 'field3': '2026-11-11', 'done': false}
        ],
        goals: [
          {'field0': 'هدف', 'field3': '2026-12-01'}
        ]);
    expect(alerts.length, 1);
    expect(alerts.first, contains('واجب'));
  });
  test('alert switches disable alerts', () {
    expect(
        ProgressDashboard.alerts(
            questions: [
              {'field0': 'س', 'field1': 'ج'}
            ],
            states: [],
            tasks: [],
            goals: [],
            now: DateTime(2026, 11, 12),
            reviewsEnabled: false),
        isEmpty);
  });
}
