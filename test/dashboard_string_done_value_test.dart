import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/dashboard_activity.dart';
import 'package:smart_horizons_academy/core/learning/dashboard_focus.dart';
import 'package:smart_horizons_academy/core/learning/home_overview.dart';

/// Follow-up to the learner-dashboard note: a plan row whose `done` is the text 'true'
/// (invalid, and rejected by StudyPlan.validate) must not crash the helpers and must
/// never count as completed. It stays unfinished, so an overdue task remains visible.
void main() {
  final now = DateTime(2026, 11, 13, 9);
  final plan = <Map<String, dynamic>>[
    {
      'id': 't1',
      'title': 'مهمة',
      'date': '2026-11-10',
      'done': 'true',
      'minutes': 30
    },
  ];

  test(
      'the overview counts the text value as unfinished and overdue, not as completed',
      () {
    final summary = HomeOverview.summary(
        nodes: const [],
        progress: const [],
        plan: plan,
        assessments: const [],
        now: now);
    expect(summary['tasksDone'], 0);
    expect(summary['overdue'], 1);
  });

  test('the streak ignores the text value and the focus helpers do not throw',
      () {
    expect(DashboardActivity.streakDays(plan, now: now), 0);
    expect(() => DashboardFocus.dueToday(plan, now: now), returnsNormally);
    expect(() => DashboardFocus.overdue(plan, now: now), returnsNormally);
  });
}
