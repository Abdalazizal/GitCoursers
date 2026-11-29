import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_report.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  test('weak threshold is read from settings and clamped to 40 to 80', () {
    expect(
        DashboardSettings.fromRecords([
          {'weakThreshold': 70}
        ]).weakThreshold,
        70);
    expect(
        DashboardSettings.fromRecords([
          {'weakThreshold': 10}
        ]).weakThreshold,
        40);
    expect(
        DashboardSettings.fromRecords([
          {'weakThreshold': 99}
        ]).weakThreshold,
        80);
    expect(DashboardSettings.fromRecords(const []).weakThreshold, 60);
  });

  test('recommendations use the configured threshold instead of a fixed 60',
      () {
    final subjects = [
      {'subject': 'الأحياء', 'percent': 65},
      {'subject': 'الكيمياء', 'percent': 50},
    ];
    final rows = HomeHub.recommendations(
        tasks: const [],
        nodes: const [],
        progress: const [],
        weakSubjects: subjects,
        now: DateTime(2026, 11, 16),
        weakBelow: 70);
    expect(rows.map((r) => r['title']).toList(), ['الأحياء', 'الكيمياء']);
    final defaults = HomeHub.recommendations(
        tasks: const [],
        nodes: const [],
        progress: const [],
        weakSubjects: subjects,
        now: DateTime(2026, 11, 16));
    expect(defaults.map((r) => r['title']).toList(), ['الكيمياء']);
  });

  test('report text states its source and lists weak subjects', () {
    final text = DashboardReport.build(
        thisWeek: 3,
        previousWeek: 2,
        overdue: 1,
        weakSubjects: const ['الرياضيات'],
        threshold: 60);
    expect(text, contains('إنجازات هذا الأسبوع: 3'));
    expect(text, contains('الرياضيات'));
    expect(text, contains('من السجلات المحلية'));
    final none = DashboardReport.build(
        thisWeek: 0,
        previousWeek: 0,
        overdue: 0,
        weakSubjects: const [],
        threshold: 60);
    expect(none, contains('لا توجد مواد أقل من 60%'));
  });
}
