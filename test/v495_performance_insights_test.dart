import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_dashboard_insights.dart';

void main() {
  test('completion handles empty periods and inconsistent legacy counts', () {
    expect(
        PerformanceDashboardInsights.completionPercent(
            {'planned': 0, 'achieved': 0}),
        isNull);
    expect(
        PerformanceDashboardInsights.completionPercent(
            {'planned': 4, 'achieved': 3}),
        75);
    expect(
        PerformanceDashboardInsights.completionPercent(
            {'planned': 4, 'achieved': 9}),
        100);
  });
  test('recommendations prioritize unfinished tasks and self assessments', () {
    final items = PerformanceDashboardInsights.recommendations(
        counts: {'planned': 5, 'achieved': 2, 'lessons': 0},
        selfAverage: 45,
        warningThreshold: 60,
        tasksVisible: true,
        lessonsVisible: true,
        assessmentsVisible: true);
    expect(items.first['title'], contains('المهام'));
    expect(items.length, 3);
  });
  test('recommendations respect selected category visibility', () {
    final items = PerformanceDashboardInsights.recommendations(
        counts: {'planned': 5, 'achieved': 0, 'lessons': 0},
        selfAverage: 30,
        warningThreshold: 60,
        tasksVisible: false,
        lessonsVisible: false,
        assessmentsVisible: false);
    expect(items.length, 1);
    expect(items.single['title'], 'تابع تقدمك');
  });
}
