import 'dart:math' as math;
import 'dart:convert';
import 'calendar_reminder_rules.dart';
import 'calendar_attachments.dart';

/// Date-aware, offline calendar. UTC timestamps are authoritative. Recurrences
/// run in a fixed offset; DST-aware named timezones require a later adapter.
class AcademicCalendar {
  static const key = 'academic_calendar_events_v1';
  static const types = <String, String>{
    'study': 'مذاكرة',
    'exam': 'اختبار',
    'project': 'مشروع',
    'meeting': 'موعد',
    'other': 'أخرى',
  };
  static const repeats = <String, String>{
    'none': 'بدون تكرار',
    'daily': 'يومياً',
    'weekly': 'أسبوعياً',
    'monthly': 'شهرياً',
  };

  /// Optional presentation/organization metadata. Old records without these
  /// keys stay valid, preserving all V4.01 locally saved appointments.
  static const priorities = <String, String>{
    'low': 'منخفضة',
    'normal': 'متوسطة',
    'high': 'عالية',
    'urgent': 'عاجلة',
  };
  static const meetingModes = <String, String>{
    'none': 'بدون اجتماع',
    'in_person': 'حضوري',
    'online': 'عبر الإنترنت',
    'hybrid': 'هجين',
  };
  static const labelColors = <String, String>{
    'blue': 'أزرق',
    'cyan': 'سماوي',
    'green': 'أخضر',
    'purple': 'بنفسجي',
    'orange': 'برتقالي',
  };
  static const statuses = <String, String>{
    'scheduled': 'قادم',
    'done': 'منجز',
    'cancelled': 'ملغي',
  };

  static Map<String, dynamic> create(
      {required String id,
      required String title,
      required DateTime startsAt,
      required DateTime endsAt,
      String type = 'study',
      String repeat = 'none',
      DateTime? until,
      String notes = '',
      String linkId = '',
      String priority = 'normal',
      String meetingMode = 'none',
      String labelColor = 'blue',
      List<int> reminderMinutes = const [],
      List<int>? reminderSeconds,
      List<String> attachmentIds = const [],
      DateTime? now}) {
    final created = (now ?? DateTime.now()).toUtc().toIso8601String();
    final row = <String, dynamic>{
      'id': id,
      'schemaVersion': 1,
      'title': title.trim(),
      'startUtc': startsAt.toUtc().toIso8601String(),
      'endUtc': endsAt.toUtc().toIso8601String(),
      'fixedOffsetMinutes': startsAt.timeZoneOffset.inMinutes,
      'repeat': repeat,
      'untilUtc': until?.toUtc().toIso8601String(),
      'type': type,
      'status': 'scheduled',
      'notes': notes.trim(),
      'linkId': linkId.trim(),
      'priority': priority,
      'meetingMode': meetingMode,
      'labelColor': labelColor,
      'reminderMinutes': List<int>.from(reminderMinutes),
      if (reminderSeconds != null)
        'reminderSeconds': List<int>.from(reminderSeconds),
      'attachmentIds': List<String>.from(attachmentIds),
      'createdAt': created,
      'updatedAt': created,
      'history': <Map<String, dynamic>>[],
      'archived': false,
    };
    final errors = validate([row]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return row;
  }

  static Map<String, dynamic> reschedule(
      Map<String, dynamic> old, DateTime startsAt, DateTime endsAt,
      {DateTime? now}) {
    final history = (old['history'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    history.add({
      'startUtc': old['startUtc'],
      'endUtc': old['endUtc'],
      'changedAt': (now ?? DateTime.now()).toUtc().toIso8601String()
    });
    if (history.length > 30) history.removeRange(0, history.length - 30);
    final result = <String, dynamic>{
      ...old,
      'startUtc': startsAt.toUtc().toIso8601String(),
      'endUtc': endsAt.toUtc().toIso8601String(),
      'fixedOffsetMinutes': startsAt.timeZoneOffset.inMinutes,
      'history': history,
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String()
    };
    final errors = validate([result]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return result;
  }

  static List<String> validate(List<Map<String, dynamic>> records) {
    if (records.length > 5000) return ['عدد المواعيد يتجاوز الحد الآمن'];
    final errors = <String>[];
    final ids = <String>{};
    for (final row in records) {
      final id = row['id'];
      if (id is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(id) ||
          !ids.add(id)) {
        errors.add('معرّف موعد مكرر أو غير صالح');
        continue;
      }
      final start = DateTime.tryParse(row['startUtc']?.toString() ?? '');
      final end = DateTime.tryParse(row['endUtc']?.toString() ?? '');
      final until = row['untilUtc'] == null
          ? null
          : DateTime.tryParse(row['untilUtc'].toString());
      if (row['schemaVersion'] != 1 ||
          row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          (row['title'] as String).length > 180 ||
          row['notes'] is! String ||
          (row['notes'] as String).length > 3000 ||
          row['linkId'] is! String ||
          (row['linkId'] as String).length > 150 ||
          row['archived'] is! bool ||
          !types.containsKey(row['type']) ||
          !statuses.containsKey(row['status']) ||
          !repeats.containsKey(row['repeat']) ||
          (row.containsKey('priority') &&
              !priorities.containsKey(row['priority'])) ||
          (row.containsKey('meetingMode') &&
              !meetingModes.containsKey(row['meetingMode'])) ||
          (row.containsKey('labelColor') &&
              !labelColors.containsKey(row['labelColor'])) ||
          !CalendarReminderRules.valid(row['reminderMinutes']) ||
          !CalendarReminderRules.validSeconds(row['reminderSeconds']) ||
          !CalendarAttachments.valid(row['attachmentIds']) ||
          row['fixedOffsetMinutes'] is! int ||
          (row['fixedOffsetMinutes'] as int).abs() > 14 * 60) {
        errors.add('حقول موعد غير صالحة: $id');
      }
      if (start == null ||
          end == null ||
          !end.isAfter(start) ||
          end.difference(start).inSeconds > 7 * 24 * 3600 ||
          (row['untilUtc'] != null &&
              (until == null || start.isAfter(until))) ||
          (row['repeat'] == 'none' && until != null)) {
        errors.add('نطاق التاريخ غير صالح: $id');
      }
      if (DateTime.tryParse(row['createdAt']?.toString() ?? '') == null ||
          DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null) {
        errors.add('طابع زمني غير صالح: $id');
      }
      final history = row['history'];
      if (history is! List ||
          history.length > 30 ||
          history.any((h) =>
              h is! Map ||
              DateTime.tryParse(h['startUtc']?.toString() ?? '') == null ||
              DateTime.tryParse(h['endUtc']?.toString() ?? '') == null ||
              DateTime.tryParse(h['changedAt']?.toString() ?? '') == null)) {
        errors.add('سجل إعادة الجدولة غير صالح: $id');
      }
    }
    return errors;
  }

  /// Expand within a bounded time window; invalid month-days are skipped.
  /// A 1-year calendar never needs more than 367 daily instances per event.
  static List<Map<String, dynamic>> occurrences(
      List<Map<String, dynamic>> events, DateTime from, DateTime until,
      {int maxPerEvent = 400}) {
    if (!until.isAfter(from)) return [];
    final results = <Map<String, dynamic>>[];
    for (final item in events) {
      if (item['archived'] == true || item['status'] == 'cancelled') continue;
      final base = DateTime.parse(item['startUtc'] as String).toUtc();
      final end = DateTime.parse(item['endUtc'] as String).toUtc();
      final duration = end.difference(base);
      final limit = item['untilUtc'] == null
          ? until.toUtc()
          : DateTime.parse(item['untilUtc'] as String).toUtc();
      final offset = item['fixedOffsetMinutes'] as int;
      final localBase = base.add(Duration(minutes: offset));
      // Skip historical recurrence cycles so an old daily event continues
      // to appear in a current-year window, without unbounded iteration.
      final days = from.toUtc().difference(base).inDays;
      final cycles = item['repeat'] == 'daily'
          ? days - 2
          : item['repeat'] == 'weekly'
              ? (days ~/ 7) - 2
              : item['repeat'] == 'monthly'
                  ? (from.toUtc().year - base.year) * 12 +
                      from.toUtc().month -
                      base.month -
                      2
                  : 0;
      final first = math.max(0, cycles);
      for (var i = first; i < first + maxPerEvent; i++) {
        DateTime occurrence;
        final cadence = item['repeat'];
        if (cadence == 'none') {
          if (i > 0) break;
          occurrence = base;
        } else if (cadence == 'daily') {
          occurrence = base.add(Duration(days: i));
        } else if (cadence == 'weekly') {
          occurrence = base.add(Duration(days: i * 7));
        } else {
          final local = DateTime.utc(localBase.year, localBase.month + i, 1,
              localBase.hour, localBase.minute, localBase.second);
          final days = DateTime.utc(local.year, local.month + 1, 0).day;
          // Advance to the next month when the required day does not exist.
          if (localBase.day > days) continue;
          occurrence = DateTime.utc(local.year, local.month, localBase.day,
                  localBase.hour, localBase.minute, localBase.second)
              .subtract(Duration(minutes: offset));
        }
        if (occurrence.isAfter(limit)) break;
        if (!occurrence.isBefore(until.toUtc())) break;
        if (occurrence.add(duration).isAfter(from.toUtc())) {
          results.add({
            ...item,
            'instanceStartUtc': occurrence.toIso8601String(),
            'instanceEndUtc': occurrence.add(duration).toIso8601String()
          });
        }
      }
    }
    results.sort((a, b) => (a['instanceStartUtc'] as String)
        .compareTo(b['instanceStartUtc'] as String));
    return results;
  }

  static List<Map<String, dynamic>> conflicts(
      List<Map<String, dynamic>> events, Map<String, dynamic> proposed,
      {int daysAhead = 90}) {
    final start = DateTime.parse(proposed['startUtc'] as String).toUtc();
    final end = start.add(Duration(days: math.max(1, daysAhead)));
    final candidates = occurrences([proposed], start, end);
    final existing = occurrences(
        events.where((e) => e['id'] != proposed['id']).toList(), start, end);
    return existing
        .where((e) => candidates.any((c) =>
            DateTime.parse(e['instanceStartUtc'] as String)
                .isBefore(DateTime.parse(c['instanceEndUtc'] as String)) &&
            DateTime.parse(c['instanceStartUtc'] as String)
                .isBefore(DateTime.parse(e['instanceEndUtc'] as String))))
        .toList();
  }

  static String toIcs(List<Map<String, dynamic>> events) {
    String escape(String value) => value
        .replaceAll('\r', '')
        .replaceAll('\\', '\\\\')
        .replaceAll('\n', '\\n')
        .replaceAll(',', '\\,')
        .replaceAll(';', '\\;');
    String stamp(String iso) {
      final utc = DateTime.parse(iso).toUtc();
      String two(int n) => n.toString().padLeft(2, '0');
      return '${utc.year.toString().padLeft(4, '0')}${two(utc.month)}${two(utc.day)}T'
          '${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
    }

    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Smart Horizons//Academic Calendar//AR'
    ];
    for (final event in events) {
      if (event['archived'] == true) continue;
      lines.addAll([
        'BEGIN:VEVENT',
        'UID:${escape(event['id'] as String)}@smart-horizons.local',
        'DTSTAMP:${stamp(event['updatedAt'] as String)}',
        'DTSTART:${stamp(event['startUtc'] as String)}',
        'DTEND:${stamp(event['endUtc'] as String)}',
        'SUMMARY:${escape(event['title'] as String)}',
        'DESCRIPTION:${escape(event['notes'] as String)}',
        if (event['status'] == 'cancelled') 'STATUS:CANCELLED',
        for (final minutes in CalendarReminderRules.offsets(event)) ...[
          'BEGIN:VALARM',
          'ACTION:DISPLAY',
          'DESCRIPTION:${escape(event['title'] as String)}',
          'TRIGGER:-PT${minutes}M',
          'END:VALARM',
        ],
        if (event['repeat'] == 'daily')
          'RRULE:FREQ=DAILY${event['untilUtc'] == null ? '' : ';UNTIL=${stamp(event['untilUtc'] as String)}'}',
        if (event['repeat'] == 'weekly')
          'RRULE:FREQ=WEEKLY${event['untilUtc'] == null ? '' : ';UNTIL=${stamp(event['untilUtc'] as String)}'}',
        if (event['repeat'] == 'monthly')
          'RRULE:FREQ=MONTHLY;BYMONTHDAY=${DateTime.parse(event['startUtc'] as String).add(Duration(minutes: event['fixedOffsetMinutes'] as int)).day}${event['untilUtc'] == null ? '' : ';UNTIL=${stamp(event['untilUtc'] as String)}'}',
        'END:VEVENT'
      ]);
    }
    lines.add('END:VCALENDAR');
    // RFC5545 folds content lines by UTF-8 octets (especially Arabic text).
    // Continuation lines start with one space. No network action occurs.
    final folded = <String>[];
    for (final line in lines) {
      final buffer = StringBuffer();
      var bytes = 0;
      for (final rune in line.runes) {
        final char = String.fromCharCode(rune);
        final width = utf8.encode(char).length;
        if (bytes + width > 75) {
          folded.add(buffer.toString());
          buffer.clear();
          buffer.write(' ');
          bytes = 1;
        }
        buffer.write(char);
        bytes += width;
      }
      folded.add(buffer.toString());
    }
    return '${folded.join('\r\n')}\r\n';
  }
}
