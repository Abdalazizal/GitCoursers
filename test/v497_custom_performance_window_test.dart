import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  test('custom historical window includes only its own timestamps', () {
    final end = DateTime(2026, 11, 10, 13, 45);
    final start = DateTime(2026, 11, 10, 12, 15);
    expect(
        PerformanceIndicators.validateWindow(
            start, end, DateTime(2026, 11, 11)),
        isNull);
    expect(
        PerformanceIndicators.withinDuration(
            '2026-11-10T13:00:00', end, end.difference(start)),
        isTrue);
    expect(
        PerformanceIndicators.withinDuration(
            '2026-11-10T12:14:00', end, end.difference(start)),
        isFalse);
  });
  test('invalid or future windows are rejected', () {
    final now = DateTime(2026, 11, 10, 15);
    expect(PerformanceIndicators.validateWindow(now, now, now), isNotNull);
    expect(
        PerformanceIndicators.validateWindow(
            now, now.add(const Duration(minutes: 1)), now),
        isNotNull);
  });
}
