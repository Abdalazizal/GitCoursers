import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';
import 'package:smart_horizons_academy/core/home/home_doctor.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';

void main() {
  final task = <String, dynamic>{
    'id': 'task-1',
    'nodeId': 'node-1',
    'title': 'مراجعة',
    'date': '2026-11-18',
    'minutes': 30,
    'durationSeconds': 1800,
    'done': false,
  };
  final journey = <String, dynamic>{
    'id': 'journey-1',
    'title': 'يومي الدراسي',
    'date': '2026-11-18',
    'createdAt': '2026-11-18T10:00:00Z',
    'minutes': 30,
    'durationSeconds': 1800,
    'steps': <Map<String, dynamic>>[],
  };

  test('link and unlink preserves journey identity and source plan', () {
    final source = [Map<String, dynamic>.from(task)];
    final linked =
        HomeJourney.linkPlanTask([journey], 'journey-1', 'task-1', source);
    expect(linked.single['planTaskId'], 'task-1');
    expect(linked.single['id'], 'journey-1');
    expect(source.single.containsKey('planTaskId'), false);
    final unlinked =
        HomeJourney.linkPlanTask(linked, 'journey-1', null, source);
    expect(unlinked.single.containsKey('planTaskId'), false);
    expect(HomeJourney.validate(unlinked), isEmpty);
  });

  test('missing plan task is rejected without changing original journey', () {
    expect(
        () =>
            HomeJourney.linkPlanTask([journey], 'journey-1', 'missing', [task]),
        throwsFormatException);
    expect(journey.containsKey('planTaskId'), false);
  });

  test('doctor flags orphaned journey plan reference without repairing it', () {
    final orphan = {...journey, 'planTaskId': 'deleted'};
    final report = HomeDoctor.inspect({
      StudyPlan.key: [task],
      HomeJourney.key: [orphan]
    });
    expect(
        report.any((r) =>
            r['key'] == 'journey_plan_links' && r['severity'] == 'warning'),
        isTrue);
    expect(orphan['planTaskId'], 'deleted');
  });
}
