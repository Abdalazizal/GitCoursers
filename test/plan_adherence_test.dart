import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/plan_adherence.dart';

void main() {
  Map<String, dynamic> task(String id, String date, bool done, int minutes) => {
        'id': id,
        'nodeId': 'node$id',
        'date': date,
        'minutes': minutes,
        'done': done,
      };

  test('empty plan has safe zero percentages', () {
    final result = PlanAdherence.calculate([], today: DateTime(2026, 11, 13));
    expect(result['adherencePercent'], 0);
    expect(result['completionPercent'], 0);
  });

  test('distinguishes overdue, due, upcoming and minutes', () {
    final result = PlanAdherence.calculate([
      task('a', '2026-11-12', false, 30),
      task('b', '2026-11-13', true, 45),
      task('c', '2026-11-14', false, 60),
    ], today: DateTime(2026, 11, 13));
    expect(result['due'], 2);
    expect(result['dueCompleted'], 1);
    expect(result['adherencePercent'], 50);
    expect(result['completionPercent'], 33);
    expect(result['overdue'], 1);
    expect(result['upcoming'], 1);
    expect(result['plannedMinutes'], 135);
    expect(result['completedMinutes'], 45);
    expect(result['remainingMinutes'], 90);
  });

  test('future completed task does not count as due', () {
    final result = PlanAdherence.calculate([
      task('a', '2026-11-14', true, 30),
    ], today: DateTime(2026, 11, 13));
    expect(result['due'], 0);
    expect(result['completionPercent'], 100);
  });

  test('invalid records are rejected', () {
    expect(
        () => PlanAdherence.calculate([
              {'id': 'broken'}
            ]),
        throwsFormatException);
  });
}
