import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_doctor.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/learning_graph.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';

void main() {
  test('missing journey step sources produce read-only warnings', () {
    final journey = HomeJourney.draft([], minutes: 30, now: DateTime.utc(2026));
    journey['steps'] = <Map<String, dynamic>>[
      {
        'id': 's1',
        'title': 'مهمة',
        'type': 'task',
        'sourceId': 'missing_task',
        'minutes': 5,
        'durationSeconds': 300,
        'done': false
      },
      {
        'id': 's2',
        'title': 'درس',
        'type': 'lesson',
        'sourceId': 'missing_lesson',
        'minutes': 5,
        'durationSeconds': 300,
        'done': false
      },
    ];
    final sources = <String, List<Map<String, dynamic>>>{
      HomeJourney.key: [journey],
      StudyPlan.key: [],
      LearningGraph.key: [],
    };
    final before = journey['steps'].toString();
    final findings = HomeDoctor.inspect(sources);
    expect(
        findings.any((r) =>
            r['key'] == 'journey_step_sources' &&
            r['severity'] == 'warning' &&
            r['detail']!.contains('1 خطوة مهمة')),
        isTrue);
    expect(journey['steps'].toString(), before);
  });

  test('unreadable plan does not produce misleading missing-link warning', () {
    final findings = HomeDoctor.inspect({
      StudyPlan.key: [],
      StudyPlanner.sessionsKey: [],
      HomeJourney.key: [],
      LearningGraph.key: [],
    }, readErrors: {
      StudyPlan.key: 'storage error'
    });
    expect(findings.any((r) => r['key'] == 'calendar_links'), isFalse);
    expect(findings.any((r) => r['key'] == 'journey_step_sources'), isFalse);
  });
}
