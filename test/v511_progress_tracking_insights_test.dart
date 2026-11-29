import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking_insights.dart';

void main() {
  final start = DateTime.utc(2026, 1, 1);
  final end = DateTime.utc(2026, 1, 9);
  test('reference dataset: completion, activity and time boundaries', () {
    final result = ProgressTrackingInsights.analyze(nodes: [
      {'id': 'a', 'level': 5, 'title': 'A'},
      {'id': 'b', 'level': 5, 'title': 'B'},
      {'id': 'c', 'level': 5, 'title': 'C'},
      {'id': 'd', 'level': 5, 'title': 'D'},
    ], progress: [
      {'id': 'a', 'status': 2, 'completedAt': start.toIso8601String()},
      {'id': 'b', 'status': 2, 'completedAt': end.toIso8601String()},
      {'id': 'c', 'status': 1},
    ], start: start, end: end, buckets: 4);
    expect(result['percent'], 50);
    expect(result['verifiedCompletions'], 2);
    expect(result['events'], [1, 0, 0, 1]);
    expect(result['active'], 1);
    expect(result['notStarted'], 1);
  });
  test('orphan, duplicate and missing timestamp are visible', () {
    final result = ProgressTrackingInsights.analyze(nodes: [
      {'id': 'a', 'level': 5},
    ], progress: [
      {'id': 'a', 'status': 2},
      {'id': 'a', 'status': 2},
      {'id': 'orphan', 'status': 1},
    ], start: start, end: end);
    expect(result['duplicateRecords'], 1);
    expect(result['orphanRecords'], 1);
    expect(result['missingTimestamps'], 1);
  });
  test('empty and invalid ranges', () {
    expect(
        ProgressTrackingInsights.analyze(
            nodes: [], progress: [], start: start, end: end)['percent'],
        isNull);
    expect(
        () => ProgressTrackingInsights.analyze(
            nodes: [], progress: [], start: end, end: start),
        throwsFormatException);
  });
}
