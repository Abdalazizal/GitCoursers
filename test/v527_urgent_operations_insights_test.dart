import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/urgent_operations_insights.dart';

void main() {
  final now = DateTime(2026, 11, 19, 10);
  Map<String, dynamic> task(String id, String date,
          {int seconds = 3600, bool done = false, String? reason}) =>
      {
        'id': id,
        'title': id,
        'date': date,
        'done': done,
        'durationSeconds': seconds,
        if (reason != null) 'postponeReason': reason,
      };

  test('daily capacity and excess use exact seconds', () {
    final result = UrgentOperationsInsights.analyze([
      task('a', '2026-11-19', seconds: 3601),
      task('b', '2026-11-19', seconds: 1800),
      task('c', '2026-11-19', seconds: 900, done: true),
    ], now, dailyCapacityMinutes: 60);
    final first = (result['daily'] as List).first as Map;
    expect(first['demandSeconds'], 5401);
    expect(first['excessSeconds'], 1801);
    expect(first['taskCount'], 2);
  });

  test('duplicate IDs excluded from all operational advice', () {
    final result = UrgentOperationsInsights.analyze([
      task('same', '2026-11-19'),
      task('same', '2026-11-19'),
      task('unique', '2026-11-19', seconds: 60),
    ], now);
    expect(result['duplicateIds'], ['same']);
    expect((result['daily'] as List).first['demandSeconds'], 60);
  });

  test('postponement reasons are counted and input remains unchanged', () {
    final row = task('a', '2026-11-18', reason: 'تعارض مع موعد');
    final result = UrgentOperationsInsights.analyze([row], now);
    expect(result['overdueCount'], 1);
    expect((result['postponeReasons'] as Map)['تعارض مع موعد'], 1);
    expect(row.containsKey('priorityScore'), false);
  });

  test('invalid capacity and window are rejected', () {
    expect(
        () =>
            UrgentOperationsInsights.analyze([], now, dailyCapacityMinutes: 0),
        throwsArgumentError);
    expect(() => UrgentOperationsInsights.analyze([], now, days: 32),
        throwsArgumentError);
  });
}
