import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_insights.dart';

void main() {
  Map<String, dynamic> event(String time) =>
      {'timestamp': time, 'type': 'task'};

  test('monthly report groups by local calendar month', () {
    final events = [
      event('2026-01-15T12:00:00'),
      event('2026-01-31T12:00:00'),
      event('2026-02-01T12:00:00')
    ];
    expect(HomeActivityInsights.byMonth(events), {'2026-01': 2, '2026-02': 1});
    expect(HomeActivityInsights.monthlyCsv(events), contains('2026-01,2'));
  });

  test('inclusive custom range excludes next day midnight', () {
    final events = [
      event('2026-03-01T00:00:00'),
      event('2026-03-02T23:59:00'),
      event('2026-03-03T00:00:00')
    ];
    final selected = HomeActivityInsights.inDateRange(events,
        from: DateTime(2026, 3, 1), through: DateTime(2026, 3, 2));
    expect(selected.length, 2);
  });

  test('gaps count calendar days, not elapsed hours', () {
    final gaps = HomeActivityInsights.gaps([
      event('2026-04-01T10:00:00'),
      event('2026-04-05T10:00:00'),
      event('2026-04-08T10:00:00')
    ]);
    expect(gaps.first['days'], 3);
    expect(gaps.last['days'], 2);
  });

  test('invalid timestamps ignored in monthly report and gaps', () {
    final events = [event('bad'), event('2026-04-01T12:00:00')];
    expect(HomeActivityInsights.byMonth(events), {'2026-04': 1});
    expect(HomeActivityInsights.gaps(events), isEmpty);
  });
}
