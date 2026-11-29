import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/calendar/academic_calendar.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final at = DateTime.utc(2026, 11, 14, 10);
  Map<String, dynamic> event(
      {String id = 'event_1', String repeat = 'none', DateTime? start}) {
    final begins = start ?? at;
    return AcademicCalendar.create(
        id: id,
        title: 'اختبار الفيزياء',
        startsAt: begins,
        endsAt: begins.add(const Duration(minutes: 60)),
        type: 'exam',
        repeat: repeat,
        now: at);
  }

  test('موعد صحيح يحدد التاريخ والحالة والمرجع', () {
    final row = event();
    expect(AcademicCalendar.validate([row]), isEmpty);
    expect(row['status'], 'scheduled');
    expect(
        AcademicCalendar.occurrences([row], at, at.add(const Duration(days: 1)))
            .length,
        1);
  });

  test('خصائص المواعيد الجديدة تعمل دون إبطال السجلات القديمة', () {
    final original = event();
    expect(AcademicCalendar.validate([original]), isEmpty);
    final previousFormat = {...original}
      ..remove('priority')
      ..remove('meetingMode')
      ..remove('labelColor');
    expect(AcademicCalendar.validate([previousFormat]), isEmpty);
    final high = AcademicCalendar.create(
        id: 'prioritized',
        title: 'جلسة دراسة',
        startsAt: at,
        endsAt: at.add(const Duration(minutes: 30)),
        priority: 'high',
        meetingMode: 'online',
        labelColor: 'cyan');
    expect(high['priority'], 'high');
    expect(high['meetingMode'], 'online');
    expect(AcademicCalendar.validate([high]), isEmpty);
    expect(
        AcademicCalendar.validate([
          {...high, 'priority': 'invalid'}
        ]),
        isNotEmpty);
    expect(
        AcademicCalendar.validate([
          {...high, 'meetingMode': 'invalid'}
        ]),
        isNotEmpty);
  });

  test('الأرشفة والإلغاء لا تظهر في الجدول النشط', () {
    final row = event();
    expect(
        AcademicCalendar.occurrences([
          {...row, 'archived': true}
        ], at, at.add(const Duration(days: 1))),
        isEmpty);
    expect(
        AcademicCalendar.occurrences([
          {...row, 'status': 'cancelled'}
        ], at, at.add(const Duration(days: 1))),
        isEmpty);
  });

  test('تكرار قديم يظل يظهر في نافذة زمنية حديثة', () {
    final old = event(repeat: 'daily', start: DateTime.utc(2020, 1, 1, 10));
    final instances = AcademicCalendar.occurrences(
        [old], at, at.add(const Duration(days: 3)));
    expect(instances.length, 3);
    expect(
        DateTime.parse(instances.first['instanceStartUtc'] as String).day, 14);
  });

  test('التكرار الشهري يتجاوز فبراير إذا لم يوجد يوم 31', () {
    final start = DateTime.utc(2026, 1, 31, 12);
    final row = event(repeat: 'monthly', start: start);
    final instances =
        AcademicCalendar.occurrences([row], start, DateTime.utc(2026, 4, 1));
    expect(instances.length, 2); // Jan 31 + Mar 31 (February skipped)
    expect(
        DateTime.parse(instances.last['instanceStartUtc'] as String).month, 3);
  });

  test('يفحص تعارض المواعيد ولا يبلغ عن الموعد نفسه', () {
    final row = event();
    final colliding =
        event(id: 'event_2', start: at.add(const Duration(minutes: 30)));
    expect(AcademicCalendar.conflicts([row], colliding).length, 1);
    expect(AcademicCalendar.conflicts([row], row), isEmpty);
    expect(
        AcademicCalendar.conflicts([row],
            event(id: 'event_3', start: at.add(const Duration(hours: 2)))),
        isEmpty);
  });

  test('إعادة الجدولة تحفظ تاريخ البداية السابق وتمنع فترات عكسية', () {
    final row = event();
    final next = AcademicCalendar.reschedule(
        row,
        at.add(const Duration(days: 1)),
        at.add(const Duration(days: 1, hours: 1)),
        now: at);
    expect((next['history'] as List).length, 1);
    expect((next['history'] as List).first['startUtc'], row['startUtc']);
    expect(
        () => AcademicCalendar.reschedule(
            row, at.add(const Duration(days: 1)), at),
        throwsFormatException);
  });

  test('ICS escapes text, folds long Arabic lines, and uses UTC', () {
    final row = {
      ...event(),
      'title': 'اختبار، فيزياء; متقدم',
      'notes': 'مهمة طويلة ${List.filled(95, 'ع').join()}\nسطر جديد'
    };
    final ics = AcademicCalendar.toIcs([row]);
    expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
    expect(ics, contains('DTSTART:20261114T100000Z'));
    expect(ics, contains('SUMMARY:اختبار، فيزياء\\; متقدم'));
    expect(ics, contains('\\nسطر جديد'));
    for (final line in ics.trim().split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75));
    }
  });

  test('يرفض التكرار غير الصالح ونسخة النسخ الاحتياطي التالفة', () {
    final row = event();
    expect(
        AcademicCalendar.validate([
          {...row, 'repeat': 'secondly'}
        ]),
        isNotEmpty);
    expect(
        AcademicCalendar.validate([
          row,
          {...row}
        ]),
        isNotEmpty);
    final good = WorkspaceBackupCodec.encode({
      AcademicCalendar.key: [row]
    });
    expect(
        WorkspaceBackupCodec.decode(
                good, [AcademicCalendar.key])[AcademicCalendar.key]!
            .length,
        1);
    final corrupted = WorkspaceBackupCodec.encode({
      AcademicCalendar.key: [
        {
          ...row,
          'endUtc': at.subtract(const Duration(minutes: 5)).toIso8601String()
        },
      ]
    });
    expect(() => WorkspaceBackupCodec.decode(corrupted, [AcademicCalendar.key]),
        throwsFormatException);
  });
}
