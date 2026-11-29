import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';
import 'package:smart_horizons_academy/core/learning/today_agenda.dart';

Map<String, dynamic> session(String title, String startsAt) => {
      'title': title,
      'startsAt': startsAt,
      'durationMinutes': 30,
      'priority': 'normal',
      'done': false
    };

void main() {
  test('agenda can be built for tomorrow and keeps only that day', () {
    final now = DateTime(2026, 11, 16, 8);
    final sessions = [
      session('اليوم', '2026-11-16T10:00:00'),
      session('غد', '2026-11-17T09:00:00')
    ];
    expect(TodayAgenda.build(sessions, now).map((r) => r['title']).toList(),
        ['اليوم']);
    expect(
        TodayAgenda.build(sessions, now, dayOffset: 1)
            .map((r) => r['title'])
            .toList(),
        ['غد']);
  });

  test(
      'study hours default to 8 to 22 and an end before the start is pushed after it',
      () {
    final defaults = DashboardSettings.fromRecords(const []);
    expect(defaults.studyStartHour, 8);
    expect(defaults.studyEndHour, 22);
    final inverted = DashboardSettings.fromRecords([
      {'studyStartHour': 9, 'studyEndHour': 7}
    ]);
    expect(inverted.studyEndHour, 10);
    expect(
        DashboardSettings.fromRecords([
          {'studyStartHour': 30}
        ]).studyStartHour,
        22);
  });
}
