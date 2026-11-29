import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_urgency.dart';
import 'package:smart_horizons_academy/core/home/home_task_actions.dart';

void main() {
  final tasks = <Map<String, dynamic>>[
    {
      'id': 'a',
      'nodeId': 'manual:a',
      'title': 'مهمة',
      'date': '2026-11-18',
      'startAt': '2026-11-18T14:25:00',
      'minutes': 30,
      'durationSeconds': 1800,
      'done': false
    },
  ];

  test('daily digest respects custom hour and minute and next local day', () {
    final before = DateTime(2026, 11, 19, 8, 30);
    expect(HomeUrgency.digestTime(tasks, before, hour: 8, minute: 45),
        DateTime(2026, 11, 19, 8, 45));
    expect(HomeUrgency.digestTime(tasks, before, hour: 8, minute: 20),
        DateTime(2026, 11, 20, 8, 20));
    expect(() => HomeUrgency.digestTime(tasks, before, hour: 24),
        throwsFormatException);
  });

  test(
      'daily digest settings survive normalization and invalid values are reset',
      () {
    final saved = HomeHub.normalizeSettings({
      'overdueDigest': false,
      'overdueDigestHour': 7,
      'overdueDigestMinute': 37
    });
    expect(saved['overdueDigest'], false);
    expect(HomeHub.normalizeSettings(saved)['overdueDigestMinute'], 37);
    expect(
        HomeHub.normalizeSettings(
            {'overdueDigestHour': 99})['overdueDigestHour'],
        18);
  });

  test('postponement keeps user-selected clock and task identity', () {
    final moved = HomeTaskActions.postpone(tasks, 'a',
        to: DateTime(2026, 11, 22, 17, 43),
        now: DateTime(2026, 11, 19),
        reason: 'تعارض');
    expect(moved.single['id'], 'a');
    expect(moved.single['date'], '2026-11-22');
    expect(DateTime.parse(moved.single['startAt'] as String).hour, 17);
    expect(DateTime.parse(moved.single['startAt'] as String).minute, 43);
    expect(moved.single['startAt'], '2026-11-22T17:43:00');
    expect(tasks.single['date'], '2026-11-18');
  });
}
