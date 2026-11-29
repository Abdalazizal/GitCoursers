import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_focus_reconciliation.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_enterprise_report.dart';

void main() {
  final day = DateTime(2026, 11, 19);
  final task = <String, dynamic>{
    'id': 't',
    'nodeId': 'lesson:t',
    'title': 'اختبار',
    'date': '2026-11-19',
    'minutes': 30,
    'durationSeconds': 1800,
    'done': false,
  };
  test('midnight ambiguity is reported without inventing a session start', () {
    final history = [
      <String, dynamic>{
        'id': 's',
        'taskId': 't',
        'seconds': 120,
        'endedAt': '2026-11-19T00:01:00',
      }
    ];
    final result =
        DayPlanFocusReconciliation.analyze([task], history, day: day);
    expect(result['uncertainMidnightSessions'], 1);
    expect(result['actualSeconds'], 120);
    final csv = DayPlanEnterpriseReport.csvWithFocus([task], history, day);
    expect(csv, contains('uncertainMidnightSessions'));
  });
  test('future sessions cannot be counted as completed evidence', () {
    final history = [
      <String, dynamic>{
        'id': 'future',
        'taskId': 't',
        'seconds': 120,
        'endedAt': '2099-11-19T12:00:00Z',
      }
    ];
    final result = DayPlanFocusReconciliation.analyze([task], history,
        day: DateTime(2099, 11, 19));
    expect(result['futureSessions'], 1);
    expect(result['actualSeconds'], 0);
  });
}
