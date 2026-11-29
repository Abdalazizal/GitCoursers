import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/calendar/academic_calendar.dart';
import 'package:smart_horizons_academy/core/calendar/calendar_reminder_rules.dart';
import 'package:smart_horizons_academy/core/calendar/calendar_view_preferences.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_reminder_strip.dart';

void main() {
  final now = DateTime.utc(2026, 11, 18, 12);

  test('horizon settings persist and reject malformed previous values', () {
    final setting =
        const CalendarViewPreferences().copyWith(reminderHorizonDays: 30);
    expect(CalendarViewPreferences.decode(setting.encode()).reminderHorizonDays,
        30);
    expect(
        CalendarViewPreferences.decode('{"initialTab":2}').reminderHorizonDays,
        7);
    expect(
        CalendarViewPreferences.decode('{"reminderHorizonDays":999}')
            .reminderHorizonDays,
        7);
  });

  test('24-hour alert for an event on day eight is visible within day seven',
      () {
    final event = AcademicCalendar.create(
        id: 'day_eight_exam',
        title: 'الاختبار النهائي',
        startsAt: now.add(const Duration(days: 8)),
        endsAt: now.add(const Duration(days: 8, hours: 1)),
        reminderMinutes: const [1440],
        now: now);
    // Occurrence expansion needs the extra day in the caller to avoid
    // dropping an alert that falls within the requested reminder horizon.
    final occurrences = AcademicCalendar.occurrences(
        [event], now, now.add(const Duration(days: 9)));
    expect(CalendarReminderRules.upcoming(occurrences, now, horizonDays: 7),
        hasLength(1));
    expect(
        CalendarReminderRules.upcoming(occurrences, now, horizonDays: 7)
            .single
            .minutesBefore,
        1440);
    expect(
        CalendarReminderRules.upcoming(occurrences, now, horizonDays: 7)
            .single
            .notifyAtUtc,
        now.add(const Duration(days: 7)));
    expect(CalendarReminderRules.upcoming(occurrences, now, horizonDays: 14),
        hasLength(1));
    expect(CalendarReminderRules.upcoming(occurrences, now, horizonDays: 0),
        isEmpty);
  });

  testWidgets('reminder panel selection and opening use callbacks',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 920));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final event = AcademicCalendar.create(
        id: 'exam_1',
        title: 'اختبار رياضيات',
        startsAt: now.add(const Duration(days: 1)),
        endsAt: now.add(const Duration(days: 1, hours: 1)),
        reminderMinutes: const [15],
        now: now);
    final alarms = CalendarReminderRules.upcoming(
        AcademicCalendar.occurrences(
            [event], now, now.add(const Duration(days: 3))),
        now,
        horizonDays: 7);
    int selectedDays = 0;
    CalendarReminder? opened;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: SingleChildScrollView(
          child: CalendarReminderStrip(
              reminders: alarms,
              horizonDays: 7,
              onHorizonChanged: (days) => selectedDays = days,
              onOpenReminder: (alarm) => opened = alarm,
              onShowAll: () {},
              androidEnabled: false,
              busy: false,
              androidSupported: false,
              onToggleAndroid: null)),
    )));
    await tester.tap(find.text('14 أيام'));
    expect(selectedDays, 14);
    await tester.tap(find.text('اختبار رياضيات'));
    expect(opened?.eventId, 'exam_1');
    expect(tester.takeException(), isNull);
  });
}
