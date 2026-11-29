import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/calendar/academic_calendar.dart';
import 'package:smart_horizons_academy/core/calendar/calendar_reminder_rules.dart';
import 'package:smart_horizons_academy/core/calendar/calendar_attachments.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_reminder_strip.dart';

void main() {
  final now = DateTime.utc(2026, 11, 17, 8);
  final start = DateTime.utc(2026, 11, 18, 10);
  final end = DateTime.utc(2026, 11, 18, 11);

  Map<String, dynamic> event(
          {List<int> reminders = const [15, 60], String repeat = 'none'}) =>
      AcademicCalendar.create(
          id: 'event_calendar_reminder_1',
          title: 'تجربة شبكات الحاسوب',
          startsAt: start,
          endsAt: end,
          now: now,
          repeat: repeat,
          reminderMinutes: reminders);

  test('Legacy event records remain valid and do not acquire invented alarms',
      () {
    final old = event()..remove('reminderMinutes');
    expect(AcademicCalendar.validate([old]), isEmpty);
    expect(CalendarReminderRules.offsets(old), isEmpty);
  });

  test('Reject duplicate, unsupported, and excessive reminder selections', () {
    // create() validates up front, so invalid lists are injected into a
    // valid record to exercise validate(), and create() must refuse them.
    Map<String, dynamic> withReminders(List<int> r) =>
        {...event(), 'reminderMinutes': r};
    for (final bad in const [
      [15, 15],
      [7],
      [0, 5, 15, 60]
    ]) {
      expect(AcademicCalendar.validate([withReminders(bad)]), isNotEmpty,
          reason: '$bad');
      expect(() => event(reminders: bad), throwsFormatException,
          reason: '$bad');
    }
    expect(AcademicCalendar.validate([event(reminders: [])]), isEmpty);
  });

  test('Reminder times are deterministic, ordered, and cancel when archived',
      () {
    final row = event();
    final instances = AcademicCalendar.occurrences(
        [row], now, now.add(const Duration(days: 4)));
    final next = CalendarReminderRules.upcoming(instances, now);
    expect(next, hasLength(2));
    expect(next.first.minutesBefore, 60);
    expect(next.last.notifyAtUtc, start.subtract(const Duration(minutes: 15)));
    expect(
        CalendarReminderRules.upcoming(
            AcademicCalendar.occurrences([
              {
                ...row,
                'archived': true,
              }
            ], now, now.add(const Duration(days: 4))),
            now),
        isEmpty);
    expect(CalendarReminderRules.upcoming(instances, now, maxCount: 1),
        hasLength(1));
  });

  test('Repeating events produce occurrence-specific reminder identities', () {
    final row = event(reminders: [5], repeat: 'daily');
    final occurrences = AcademicCalendar.occurrences(
        [row], start, start.add(const Duration(days: 3)));
    final alarms = CalendarReminderRules.upcoming(occurrences, now);
    expect(alarms, hasLength(3));
    expect(alarms.map((r) => r.identity).toSet().length, 3);
  });

  test('iCalendar export includes alerts but never changes the event', () {
    final original = event();
    final export = AcademicCalendar.toIcs([original]);
    expect(export, contains('BEGIN:VALARM'));
    expect(export, contains('TRIGGER:-PT15M'));
    expect(export, contains('TRIGGER:-PT60M'));
    expect(original['status'], 'scheduled');
  });

  test(
      'Offline file attachments reference existing library bytes without copying',
      () {
    final row = AcademicCalendar.create(
        id: 'event_attached',
        title: 'مراجعة الكتاب',
        startsAt: start,
        endsAt: end,
        now: now,
        attachmentIds: ['file_pdf123', 'file_notes789']);
    expect(AcademicCalendar.validate([row]), isEmpty);
    expect(CalendarAttachments.linked(row), ['file_pdf123', 'file_notes789']);
    final old = {...row}..remove('attachmentIds');
    expect(AcademicCalendar.validate([old]), isEmpty);
    expect(CalendarAttachments.linked(old), isEmpty);
    expect(
        CalendarAttachments.missingIds(row, [
          {'id': 'file_pdf123', 'name': 'كتاب.pdf'}
        ]),
        ['file_notes789']);
    expect(
        AcademicCalendar.validate([
          {
            ...row,
            'attachmentIds': ['file_pdf123', 'file_pdf123']
          }
        ]),
        isNotEmpty);
    expect(
        AcademicCalendar.validate([
          {
            ...row,
            'attachmentIds': ['file_x', 'not_a_file']
          }
        ]),
        isNotEmpty);
  });

  testWidgets('Calendar reminder panel shows only persisted reminder values',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final alarms = CalendarReminderRules.upcoming(
        AcademicCalendar.occurrences(
            [event()], now, now.add(const Duration(days: 4))),
        now);
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: SingleChildScrollView(
          child: CalendarReminderStrip(
              reminders: alarms,
              onShowAll: () => opened++,
              onToggleAndroid: () {},
              androidEnabled: false,
              busy: false,
              androidSupported: false)),
    )));
    expect(find.text('تذكيرات التقويم'), findsOneWidget);
    expect(find.textContaining('2 تنبيه مجدول'), findsOneWidget);
    expect(find.textContaining('على الويب'), findsOneWidget);
    await tester.tap(find.text('مركز التنبيهات'));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });
}
