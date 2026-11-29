import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_schedule_insights.dart';

Map<String, dynamic> session(String id, String start, int minutes) => {
      'id': id,
      'title': 'جلسة $id',
      'startsAt': start,
      'durationMinutes': minutes,
      'priority': 'normal',
      'done': false,
    };

void main() {
  test('overlap is flagged without changing original sessions', () {
    final rows = [
      session('a', '2026-11-14T09:00:00', 60),
      session('b', '2026-11-14T09:45:00', 45),
      session('c', '2026-11-14T10:30:00', 20),
    ];
    final clashes =
        HomeScheduleInsights.conflicts(rows, DateTime(2026, 11, 14));
    expect(clashes.length, 1);
    expect(clashes.single['firstId'], 'a');
    expect(clashes.single['secondId'], 'b');
    expect(rows.first['startsAt'], '2026-11-14T09:00:00');
  });
}
