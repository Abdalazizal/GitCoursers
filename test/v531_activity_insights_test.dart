import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_insights.dart';

void main() {
  test('half-open comparison avoids boundary double count', () {
    final rows = [
      {'timestamp': '2026-11-01T00:00:00Z'},
      {'timestamp': '2026-11-08T00:00:00Z'},
      {'timestamp': '2026-11-15T00:00:00Z'},
    ];
    final result = HomeActivityInsights.compare(rows,
        start: DateTime.utc(2026, 11, 8), end: DateTime.utc(2026, 11, 15));
    expect(result['previous'], 1);
    expect(result['current'], 1);
  });

  test('invalid timestamps are reported, not counted in weekly buckets', () {
    final rows = [
      {'timestamp': 'bad'},
      {'timestamp': '2026-11-10T10:00:00Z'}
    ];
    expect(HomeActivityInsights.quality(rows)['invalidTimestamp'], 1);
    expect(
        HomeActivityInsights.byWeek(rows).values.fold<int>(0, (a, b) => a + b),
        1);
  });

  test('report protects spreadsheet formula cells', () {
    final csv = HomeActivityInsights.reportCsv([
      {'timestamp': '2026-11-10T10:00:00Z', 'type': '=cmd'},
    ]);
    expect(csv, contains("'=cmd"));
  });
}
