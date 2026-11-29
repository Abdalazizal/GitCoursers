import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_source_health.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/assessment_engine.dart';

void main() {
  test('empty new workspace is valid, a malformed plan is not a trusted zero',
      () {
    expect(
        HomeSourceHealth.problems(
            tasks: [], nodes: [], progress: [], assessments: []),
        isEmpty);
    final problems = HomeSourceHealth.problems(tasks: [
      {
        'id': 'x',
        'nodeId': 'lesson_1',
        'title': 'مراجعة',
        'date': '2026-02-30',
        'minutes': 30,
        'done': false,
      }
    ], nodes: [], progress: [], assessments: []);
    expect(problems.containsKey(StudyPlan.key), true);
  });

  test('self-assessment must have unique ID and valid finite percentage', () {
    final good = <String, dynamic>{
      'id': 'attempt_1',
      'completedAt': '2026-11-14T10:00:00Z',
      'percent': 80,
      'bySubject': <String, dynamic>{}
    };
    expect(HomeSourceHealth.assessmentsValid([good]), true);
    expect(HomeSourceHealth.assessmentsValid([good, good]), false);
    expect(
        HomeSourceHealth.assessmentsValid([
          {
            ...good,
            'percent': double.nan,
          }
        ]),
        false);
    final problems = HomeSourceHealth.problems(
        tasks: [],
        nodes: [],
        progress: [],
        assessments: [
          {...good, 'percent': 200}
        ]);
    expect(problems.containsKey(AssessmentEngine.historyKey), true);
  });
}
