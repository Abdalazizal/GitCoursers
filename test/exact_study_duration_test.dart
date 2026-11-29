import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/day_timeline.dart';
import 'package:smart_horizons_academy/core/learning/plan_adherence.dart';

void main() {
  test('one second remains exact, legacy minutes still work', () {
    expect(StudyDuration.seconds({'minutes': 1, 'durationSeconds': 1}), 1);
    expect(StudyDuration.seconds({'minutes': 2}), 120);
    expect(StudyDuration.clock(91), '01:31');
  });
  test('study-plan validation accepts 1 second and reports exact seconds', () {
    final row = <String, dynamic>{
      'id': 'one',
      'nodeId': 'manual:one',
      'title': 'Quick',
      'date': '2026-11-18',
      'minutes': 1,
      'durationSeconds': 1,
      'done': false
    };
    expect(StudyPlan.validate([row]), isEmpty);
    expect(StudyPlan.summary([row])['durationSeconds'], 1);
    expect(PlanAdherence.calculate([row])['plannedSeconds'], 1);
  });
  test('task times preserve sub-minute planned and actual seconds', () {
    final rows = DayTimeline.taskTimes([
      {
        'id': 't',
        'title': 'Short',
        'date': '2026-11-18',
        'minutes': 1,
        'durationSeconds': 12
      }
    ], [], DateTime(2026, 11, 18));
    expect(rows.single['plannedSeconds'], 12);
  });
}
