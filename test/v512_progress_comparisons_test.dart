import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking_comparisons.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'subject', 'level': 1, 'title': 'Math'},
    {'id': 'track', 'level': 2, 'parentId': 'subject', 'title': 'Basics'},
    {'id': 'unit', 'level': 4, 'parentId': 'track', 'title': 'Numbers'},
    {'id': 'l1', 'level': 5, 'parentId': 'unit'},
    {'id': 'l2', 'level': 5, 'parentId': 'unit'},
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'l1', 'status': 2},
    {'id': 'l2', 'status': 1},
  ];
  test('known group completion and status', () {
    for (final level in [1, 2, 4]) {
      final rows = ProgressTrackingComparisons.byGroup(
          nodes: nodes, progress: progress, level: level);
      expect(rows.single['total'], 2);
      expect(rows.single['done'], 1);
      expect(rows.single['active'], 1);
      expect(rows.single['percent'], 50);
    }
  });
  test('unknown group and empty data', () {
    expect(
        ProgressTrackingComparisons.byGroup(
            nodes: [], progress: progress, level: 2),
        isEmpty);
    expect(
        () => ProgressTrackingComparisons.byGroup(
            nodes: nodes, progress: progress, level: 3),
        throwsFormatException);
  });
  test('CSV protects spreadsheet formulas and validates dates', () {
    final rows = [
      {'name': '=1+1', 'total': 1, 'done': 1, 'active': 0, 'percent': 100}
    ];
    final start = DateTime.utc(2026, 1, 1);
    final end = DateTime.utc(2026, 1, 2);
    final csv = ProgressTrackingComparisons.csv(
        start: start, end: end, groups: rows, dimension: 'track');
    expect(csv, contains("'=1+1"));
    expect(
        () => ProgressTrackingComparisons.csv(
            start: end, end: start, groups: rows, dimension: 'track'),
        throwsFormatException);
  });
}
