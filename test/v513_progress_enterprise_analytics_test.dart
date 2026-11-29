import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/progress_enterprise_analytics.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';

void main() {
  final start = DateTime(2026, 11, 1);
  final end = DateTime(2026, 11, 30, 23, 59);
  final nodes = <Map<String, dynamic>>[
    {'id': 'track', 'title': 'المسار', 'level': 2},
    {'id': 'course', 'title': 'الدورة', 'level': 3, 'parentId': 'track'},
    {'id': 'unit', 'title': 'الوحدة', 'level': 4, 'parentId': 'course'},
    {'id': 'lesson', 'title': 'الدرس', 'level': 5, 'parentId': 'unit'},
  ];
  test('Known hierarchy and planned outcomes', () {
    final result = ProgressEnterpriseAnalytics.analyze(
        nodes: nodes,
        progress: [
          {'id': 'lesson', 'status': 2}
        ],
        plan: [
          {
            'id': 'task',
            'nodeId': 'lesson',
            'title': 'عمل',
            'date': '2026-11-05',
            'done': false
          }
        ],
        start: start,
        end: end,
        now: DateTime(2026, 11, 10));
    expect(result['groups'].length, 3);
    expect(result['groups'].every((e) => e['percent'] == 100), true);
    expect(result['planned'], 1);
    expect(result['overdue'], 1);
    expect(result['plannedPercent'], 0);
  });
  test('History records only real transitions', () {
    final first =
        LessonProgress.update([], 'lesson', 1, now: DateTime.utc(2026, 11, 2));
    final second = LessonProgress.update(first, 'lesson', 2,
        now: DateTime.utc(2026, 11, 3));
    final same = LessonProgress.update(second, 'lesson', 2,
        now: DateTime.utc(2026, 11, 4));
    expect((same.first['transitions'] as List).length, 2);
    final result = ProgressEnterpriseAnalytics.analyze(
        nodes: nodes, progress: same, plan: [], start: start, end: end);
    expect(result['transitions'], 2);
    expect(result['regressions'], 0);
  });
  test('Invalid plan dates and missing nodes are counted', () {
    final result = ProgressEnterpriseAnalytics.analyze(
        nodes: nodes,
        progress: [],
        plan: [
          {'date': '2026-02-31', 'nodeId': 'missing'},
          {'date': '2026-11-05', 'nodeId': 'missing', 'done': true}
        ],
        start: start,
        end: end);
    expect(result['quality']['invalidPlanDates'], 1);
    expect(result['quality']['missingPlanNodes'], 1);
  });
  test('CSV neutralizes formula injection', () {
    final result = ProgressEnterpriseAnalytics.analyze(nodes: [
      {'id': 'x', 'title': '=HYPERLINK(1)', 'level': 2},
      {'id': 'y', 'title': 'درس', 'level': 5, 'parentId': 'x'}
    ], progress: [], plan: [], start: start, end: end);
    final csv =
        ProgressEnterpriseAnalytics.csv(result: result, start: start, end: end);
    expect(csv.contains("'=HYPERLINK"), true);
  });
  test('Invalid time windows are rejected', () {
    expect(
        () => ProgressEnterpriseAnalytics.analyze(
            nodes: [], progress: [], plan: [], start: end, end: start),
        throwsFormatException);
  });
}
