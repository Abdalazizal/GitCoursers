import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/unified_progress.dart';

void main() {
  test('empty records produce safe summary', () {
    final data = UnifiedProgress.summarize(
        sessions: [],
        history: [],
        questions: [],
        reviewStates: [],
        goals: [],
        now: DateTime(2026, 11, 13));
    expect(data['averageScore'], isNull);
    expect(data['dueReviews'], 0);
    expect(data['pendingGoals'], 0);
  });
  test('open goals are counted without mutating data', () {
    final goals = <Map<String, dynamic>>[
      {'done': false},
      {'done': true}
    ];
    final data = UnifiedProgress.summarize(
        sessions: [],
        history: [],
        questions: [],
        reviewStates: [],
        goals: goals,
        now: DateTime(2026, 11, 13));
    expect(data['pendingGoals'], 1);
    expect(goals.length, 2);
  });
  test('lesson statuses are counted from progress records only', () {
    final data = UnifiedProgress.summarize(
        sessions: [],
        history: [],
        questions: [],
        reviewStates: [],
        goals: [],
        now: DateTime(2026, 11, 13),
        lessonProgress: [
          {'id': 'a', 'status': 0},
          {'id': 'b', 'status': 1},
          {'id': 'c', 'status': 2},
        ]);
    final lessons = data['lessons'] as Map<String, int>;
    expect(lessons['notStarted'], 1);
    expect(lessons['inProgress'], 1);
    expect(lessons['completed'], 1);
    expect(lessons['total'], 3);
    expect(lessons['invalid'], 0);
  });
  test('duplicate and malformed lesson rows never inflate totals', () {
    final counts = UnifiedProgress.lessonCounts([
      {'id': 'a', 'status': 2},
      {'id': 'a', 'status': 2},
      {'id': 'b', 'status': 7},
      {'id': '', 'status': 1},
      {'status': 1},
      {'id': 'c', 'status': 'done'},
    ]);
    expect(counts['completed'], 1);
    expect(counts['total'], 1);
    expect(counts['invalid'], 5);
  });
  test('no lesson records yields zero counts, not missing data', () {
    final counts = UnifiedProgress.lessonCounts([]);
    expect(counts['total'], 0);
    expect(counts['invalid'], 0);
  });
}
