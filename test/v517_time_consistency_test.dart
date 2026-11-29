import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_alerts.dart';

void main() {
  test('custom alert snooze retains exact selected minute', () {
    final chosen = DateTime(2026, 11, 20, 16, 47);
    final saved = HomeAlerts.snooze([], 'task:one', chosen);
    expect(DateTime.parse(saved.single['until'] as String), chosen);
  });
  test('rescheduling the same alert replaces the previous deadline', () {
    final first =
        HomeAlerts.snooze([], 'task:one', DateTime(2026, 11, 20, 9, 13));
    final second =
        HomeAlerts.snooze(first, 'task:one', DateTime(2026, 11, 21, 21, 51));
    expect(second.length, 1);
    expect(DateTime.parse(second.single['until'] as String).minute, 51);
  });
}
