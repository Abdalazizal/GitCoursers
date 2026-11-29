import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_doctor.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';

void main() {
  test('detect corrupt plan, unreadable source, dangling calendar link', () {
    final issues = HomeDoctor.inspect({
      StudyPlan.key: [
        {
          'id': 'a',
          'title': 'خطأ',
          'nodeId': 'n',
          'date': '2026-11-13',
          'minutes': 0,
          'done': false
        },
      ],
      StudyPlanner.sessionsKey: [
        {
          'id': 'e',
          'title': 'جلسة',
          'startsAt': '2026-11-13T12:00:00',
          'durationMinutes': 30,
          'priority': 'normal',
          'sourcePlanId': 'removed'
        },
      ],
    }, readErrors: {
      'home_resume_points_v1': 'Unreadable JSON'
    });
    expect(
        issues
            .any((e) => e['key'] == StudyPlan.key && e['severity'] == 'error'),
        true);
    expect(
        issues.any(
            (e) => e['key'] == 'calendar_links' && e['severity'] == 'warning'),
        true);
    expect(
        issues.any((e) =>
            e['key'] == 'home_resume_points_v1' && e['severity'] == 'error'),
        true);
  });
}
