import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/assessments/objective_quiz.dart';
import 'package:smart_horizons_academy/core/learning/assessment_engine.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 't1', 'title': 'مسار أ', 'level': 2, 'parentId': ''},
    {'id': 't2', 'title': 'مسار ب', 'level': 2, 'parentId': ''},
    {'id': 't3', 'title': 'مسار ج', 'level': 2, 'parentId': ''},
    {'id': 'l1', 'title': 'درس 1', 'level': 5, 'parentId': 't1'},
    {'id': 'l2', 'title': 'درس 2', 'level': 5, 'parentId': 't1'},
    {'id': 'l3', 'title': 'درس 3', 'level': 5, 'parentId': 't2'},
  ];
  final progress = [
    {
      'id': 'l1',
      'status': 2,
      'updatedAt': '2026-11-10T08:00:00.000Z',
      'completedAt': '2026-11-10T08:00:00.000Z'
    },
  ];
  final assessments = <Map<String, dynamic>>[
    {'percent': 100, 'grading': 'objective_auto', 'trackId': 't1'},
    {'percent': 60, 'grading': 'self_reported', 'trackId': 't1'},
    {'percent': 0, 'grading': 'self_reported', 'trackId': 't2'},
    {'percent': 90, 'grading': 'self_reported', 'trackId': 't3'},
    {'percent': 75, 'grading': 'self_reported', 'trackId': ''},
    {'percent': 75, 'grading': 'self_reported', 'trackId': 'ghost'},
    {'percent': 75, 'grading': 'self_reported'},
  ];

  Map<String, dynamic> byTrack(List<Map<String, dynamic>> rows, String track) =>
      rows.firstWhere((r) => r['track'] == track);

  test('track percentage weights 80% lessons and 20% linked assessments', () {
    // Lessons: 1 of 2 completed = 50%. Assessments linked to t1: (100 + 60) / 2 = 80%.
    // Weighted: 0.8 * 50 + 0.2 * 80 = 56.
    final t1 = byTrack(
        ProgressTracking.summaries(nodes, progress, assessments: assessments),
        'مسار أ');
    expect(t1['lessonPercent'], 50);
    expect(t1['assessmentPercent'], 80);
    expect(t1['percent'], 56);
  });

  test('a track with no linked assessments keeps the lesson percentage alone',
      () {
    final rows =
        ProgressTracking.summaries(nodes, progress, assessments: assessments);
    final t2 = byTrack(rows, 'مسار ب');
    expect(t2['assessmentPercent'], 0);
    expect(t2['percent'], 0);

    final alone =
        byTrack(ProgressTracking.summaries(nodes, progress), 'مسار أ');
    expect(alone['assessmentPercent'], isNull);
    expect(alone['percent'], 50);
  });

  test(
      'a track with assessments but no lessons does not get a weighted percentage',
      () {
    final t3 = byTrack(
        ProgressTracking.summaries(nodes, progress, assessments: assessments),
        'مسار ج');
    expect(t3['total'], 0);
    expect(t3['assessmentPercent'], 90);
    expect(t3['percent'], 0);
  });

  test('assessments without a valid track id are ignored', () {
    final withNoise = ProgressTracking.summaries(nodes, progress, assessments: [
      {'percent': 100, 'trackId': ''},
      {'percent': 100, 'trackId': 'ghost'},
      {'percent': 100},
    ]);
    expect(byTrack(withNoise, 'مسار أ')['assessmentPercent'], isNull);
  });

  test('trackOptions gives id and title sorted by title', () {
    final options = ProgressTracking.trackOptions(nodes);
    expect(options.map((o) => o['id']).toList(), ['t1', 't2', 't3']);
    expect(options.first['title'], 'مسار أ');
  });

  test('self-reported and objective records store the chosen track id', () {
    final question = {
      'id': 'q',
      'prompt': 'سؤال',
      'options': ['أ', 'ب', 'ج', 'د'],
      'correctIndex': 0,
      'subject': 'م'
    };
    final objective = ObjectiveQuiz.grade(
        questions: [question],
        answers: [0],
        completedAt: DateTime(2026, 11, 16),
        trackId: 't1');
    expect(objective['trackId'], 't1');

    final recall = AssessmentEngine.result(questions: [
      {'field0': 'س', 'field1': 'ج', 'field2': 'م'}
    ], recalled: [
      true
    ], completedAt: DateTime(2026, 11, 16), trackId: 't2');
    expect(recall['trackId'], 't2');

    final unlinked = AssessmentEngine.result(questions: [
      {'field0': 'س', 'field1': 'ج', 'field2': 'م'}
    ], recalled: [
      true
    ], completedAt: DateTime(2026, 11, 16));
    expect(unlinked['trackId'], '');
  });
}
