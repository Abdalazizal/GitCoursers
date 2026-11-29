import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 't1', 'title': 'مسار أ', 'level': 2, 'parentId': ''},
    {'id': 'u1', 'title': 'وحدة أ', 'level': 4, 'parentId': 't1'},
    {'id': 'l1', 'title': 'درس 1', 'level': 5, 'parentId': 'u1'},
    {'id': 'l2', 'title': 'درس 2', 'level': 5, 'parentId': 'u1'},
    {'id': 't2', 'title': 'مسار ب', 'level': 2, 'parentId': ''},
    {'id': 'u2', 'title': 'وحدة ب', 'level': 4, 'parentId': 't2'},
    {'id': 'l3', 'title': 'درس 3', 'level': 5, 'parentId': 'u2'},
  ];
  final now = DateTime(2026, 11, 16, 12);

  List<String> ids(List<Map<String, dynamic>> rows) =>
      [for (final r in rows) r['id'] as String];

  Map<String, dynamic> track(List<Map<String, dynamic>> rows, String title) =>
      rows.firstWhere((r) => r['track'] == title);

  test('manual completion alone counts when the position rule is off', () {
    final progress = [
      {'id': 'l1', 'status': 2, 'positionAtCompletion': 50}
    ];
    expect(
        track(ProgressTracking.summaries(nodes, progress), 'مسار أ')[
            'lessonPercent'],
        50);
  });

  test(
      'with the position rule on, a lesson completed below the minimum does not count',
      () {
    final progress = [
      {'id': 'l1', 'status': 2, 'positionAtCompletion': 50}
    ];
    final t1 = track(
        ProgressTracking.summaries(nodes, progress,
            requirePosition: true, minPosition: 90),
        'مسار أ');
    expect(t1['lessonPercent'], 0);
  });

  test(
      'a lesson completed at or past the minimum counts under the position rule',
      () {
    final progress = [
      {'id': 'l1', 'status': 2, 'positionAtCompletion': 95}
    ];
    final t1 = track(
        ProgressTracking.summaries(nodes, progress,
            requirePosition: true, minPosition: 90),
        'مسار أ');
    expect(t1['lessonPercent'], 50);
  });

  test(
      'a completed lesson with no recorded position does not satisfy the position rule',
      () {
    expect(ProgressTracking.isComplete({'status': 2}), isTrue);
    expect(ProgressTracking.isComplete({'status': 2}, requirePosition: true),
        isFalse);
    expect(
        ProgressTracking.isComplete({'status': 1, 'position': 100},
            requirePosition: true),
        isFalse);
  });

  test(
      'completing a lesson keeps the position reached before completion, and drops the live position',
      () {
    final done = LessonProgress.update([
      {
        'id': 'l1',
        'status': 1,
        'position': 60,
        'updatedAt': '2026-11-15T12:00:00.000Z'
      }
    ], 'l1', 2, now: DateTime.utc(2026, 11, 16));
    expect(done.single['positionAtCompletion'], 60);
    expect(done.single.containsKey('position'), isFalse);
  });

  test('completion rule defaults to off at 90% and rejects invalid minimums',
      () {
    expect(ProgressTracking.completionRule(const []),
        {'requirePosition': false, 'minPosition': 90});
    expect(
        ProgressTracking.completionRule([
          {'requirePosition': true, 'minPosition': 70}
        ]),
        {'requirePosition': true, 'minPosition': 70});
    expect(
        () => ProgressTracking.setCompletionRule(
            requirePosition: true, minPosition: 45),
        throwsFormatException);
  });

  test('unit filter keeps lessons of the chosen unit', () {
    final progress = [
      {'id': 'l3', 'status': 1, 'updatedAt': '2026-11-15T12:00:00.000Z'}
    ];
    expect(
        ids(ProgressTracking.lessonRows(nodes, progress,
            unit: 'وحدة أ', now: now)),
        ['l1', 'l2']);
    expect(
        ids(ProgressTracking.lessonRows(nodes, progress,
            unit: 'وحدة ب', now: now)),
        ['l3']);
    expect(
        ids(ProgressTracking.lessonRows(nodes, progress,
            unit: 'وحدة ب', status: 'active', now: now)),
        ['l3']);
  });
}
