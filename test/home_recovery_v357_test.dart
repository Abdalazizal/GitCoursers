import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recovery.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  final now = DateTime(2026, 11, 13);
  Map<String, dynamic> task(String id, String date, int minutes,
          {bool done = false}) =>
      {
        'id': id,
        'title': id,
        'date': date,
        'minutes': minutes,
        'nodeId': 'manual:$id',
        'done': done
      };

  test('overdue tasks fill only free capacity without moving future work', () {
    final original = [
      task('old1', '2026-11-09', 30),
      task('old2', '2026-11-12', 25),
      task('future', '2026-11-13', 45),
      task('complete', '2026-11-01', 40, done: true)
    ];
    final proposal = HomeRecovery.proposal(
        tasks: original, now: now, dailyMinutes: 60, horizonDays: 3);
    final plan = (proposal['plan'] as List).cast<Map<String, dynamic>>();
    expect(plan.firstWhere((e) => e['id'] == 'old1')['date'], '2026-11-14');
    expect(plan.firstWhere((e) => e['id'] == 'old2')['date'], '2026-11-14');
    expect(plan.firstWhere((e) => e['id'] == 'future')['date'], '2026-11-13');
    expect(plan.firstWhere((e) => e['id'] == 'complete')['date'], '2026-11-01');
    expect(original[0]['date'], '2026-11-09');
    expect(proposal['assigned'], 2);
    expect(proposal['unassigned'], 0);
  });

  test('does not overbook or erase an unassignable overdue task', () {
    final original = [
      task('huge', '2026-11-01', 120),
      task('old', '2026-11-02', 30),
      task('busy', '2026-11-13', 55)
    ];
    final proposal = HomeRecovery.proposal(
        tasks: original, now: now, dailyMinutes: 60, horizonDays: 1);
    expect(proposal['assigned'], 0);
    expect(proposal['unassigned'], 2);
    expect((proposal['plan'] as List)[0]['date'], '2026-11-01');
    expect(
        HomeHub.urgent(
                (proposal['plan'] as List).cast<Map<String, dynamic>>(), now)
            .length,
        2);
  });

  test('rejects invalid capacity parameters', () {
    expect(() => HomeRecovery.proposal(tasks: [], now: now, dailyMinutes: 0),
        throwsFormatException);
  });
}
