import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';
import 'package:smart_horizons_academy/core/learning/duration_migration.dart';
import 'package:smart_horizons_academy/core/calendar/calendar_reminder_rules.dart';
import 'package:smart_horizons_academy/core/calendar/academic_calendar.dart';
import 'package:smart_horizons_academy/core/notifications/reminder_schedule.dart';

void main() {
  test('exact duration survives normalization and repeated migration', () {
    final record = {'id': 'one', 'minutes': 2, 'durationSeconds': 75};
    final first = DurationMigration.migrateRecord('stage3_study_plan', record);
    expect(first['durationSeconds'], 75);
    expect(first['minutes'], 2);
    expect(DurationMigration.migrateRecord('stage3_study_plan', first), first);
    expect(StudyDuration.seconds(first), 75);
  });

  test('legacy minutes are upgraded without altering other fields', () {
    final result = DurationMigration.migrateRecord(
        'stage3_study_plan', {'id': 'legacy', 'minutes': 3, 'title': 'اختبار'});
    expect(result['durationSeconds'], 180);
    expect(result['title'], 'اختبار');
  });

  test('invalid canonical seconds never fall back to rounded legacy minutes',
      () {
    expect(StudyDuration.seconds({'durationSeconds': -1, 'minutes': 5}), 0);
    expect(
        () => StudyDuration.normalized({'durationSeconds': -1, 'minutes': 5}),
        throwsFormatException);
  });

  test('settings migration includes long break and daily goal', () {
    final migrated = DurationMigration.migrateSettings({
      'longBreakMinutes': 5,
      'dailyGoalSeconds': 125,
      'dailyGoalMinutes': 10,
    });
    expect(migrated['longBreakSeconds'], 300);
    expect(migrated['dailyGoalSeconds'], 125);
    expect(migrated['dailyGoalMinutes'], 3);
  });

  test('calendar reminder seconds preserve sub-minute offset', () {
    final start = DateTime.utc(2026, 11, 19, 10);
    final event = AcademicCalendar.create(
        id: 'a1',
        title: 'موعد',
        startsAt: start,
        endsAt: start.add(const Duration(minutes: 5)),
        reminderSeconds: [75]);
    expect(AcademicCalendar.validate([event]), isEmpty);
    final occurrences = [
      {...event, 'instanceStartUtc': start.toIso8601String()}
    ];
    final reminders = CalendarReminderRules.upcoming(
        occurrences, start.subtract(const Duration(minutes: 3)));
    expect(reminders.single.secondsBefore, 75);
    expect(reminders.single.notifyAtUtc,
        start.subtract(const Duration(seconds: 75)));
  });

  test('old calendar reminder offsets remain compatible', () {
    expect(
        CalendarReminderRules.offsetsSeconds({
          'reminderMinutes': [5, 15]
        }),
        [300, 900]);
    expect(CalendarReminderRules.validSeconds([75, 75]), isFalse);
  });

  test('study reminder accepts seconds-based lead time', () {
    final start = DateTime.utc(2026, 11, 19, 10);
    final session = {
      'title': 'جلسة',
      'startsAt': start.toIso8601String(),
      'durationSeconds': 75,
      'durationMinutes': 2,
      'priority': 'normal'
    };
    final result = ReminderSchedule.scheduledAt(
        session, 0, start.subtract(const Duration(minutes: 3)),
        secondsBefore: 75);
    expect(result, start.subtract(const Duration(seconds: 75)));
  });
}
