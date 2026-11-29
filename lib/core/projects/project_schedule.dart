import 'dart:convert';

import 'project_workflow.dart';

/// Upcoming deadlines for projects, milestones and open tasks, plus the
/// reminder plan and calendar export built from them. Pure functions: the
/// caller supplies `now`, and dates are compared by local calendar day.
class ProjectSchedule {
  static const horizonDays = 14;
  static const maxItems = 200;
  static const exportLimit = 2000;
  static const reminderHour = 8;
  static const maxReminders = 60;

  /// Notification IDs for project reminders start here, away from the study
  /// planner's hashed IDs and the overdue digest.
  static const reminderIdBase = 40000000;

  static int _dayIndex(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  static DateTime? _localDay(dynamic iso) {
    final t = DateTime.tryParse(iso?.toString() ?? '');
    if (t == null) return null;
    final l = t.toLocal();
    return DateTime(l.year, l.month, l.day);
  }

  /// Items due up to [horizon] days from today, overdue ones included. Archived
  /// projects, completed projects, done tasks and done milestones are skipped.
  static List<Map<String, dynamic>> items(
      List<Map<String, dynamic>> projects, List<Map<String, dynamic>> tasks,
      {required DateTime now,
      int horizon = horizonDays,
      int limit = maxItems}) {
    final today = DateTime(now.year, now.month, now.day);
    final last = _dayIndex(today) + horizon;
    final open = <String, Map<String, dynamic>>{
      for (final p in projects)
        if (p['archived'] != true &&
            p['status'] != 'completed' &&
            ProjectWorkflow.stateOf(p) != 'completed')
          p['id'].toString(): p,
    };
    final out = <Map<String, dynamic>>[];
    void add(String kind, String uid, String title, DateTime day) {
      if (_dayIndex(day) > last) return;
      out.add({
        'kind': kind,
        'uid': uid,
        'title': title,
        'day': day,
        'days': _dayIndex(day) - _dayIndex(today)
      });
    }

    for (final p in open.values) {
      final pid = p['id'].toString();
      final day = _localDay(p['dueUtc']);
      if (day != null) {
        add('project', 'project-$pid', p['title'].toString(), day);
      }
      for (final m in (p['milestones'] as List? ?? const [])) {
        if (m is! Map || m['done'] == true) continue;
        final parsed = ProjectWorkflow.parseDate(m['due']?.toString() ?? '');
        if (parsed == null) continue;
        add('milestone', 'milestone-$pid-${m['id']}', m['title'].toString(),
            DateTime(parsed.year, parsed.month, parsed.day));
      }
    }
    for (final t in tasks) {
      if (t['status'] == 'done') continue;
      final p = open[t['projectId']?.toString()];
      if (p == null) continue;
      final day = _localDay(t['dueUtc']);
      if (day != null) {
        add('task', 'task-${t['id']}', t['title'].toString(), day);
      }
    }
    out.sort((a, b) {
      final byDay = _dayIndex(a['day'] as DateTime)
          .compareTo(_dayIndex(b['day'] as DateTime));
      return byDay != 0
          ? byDay
          : a['title'].toString().compareTo(b['title'].toString());
    });
    return out.take(limit).toList();
  }

  /// One reminder at 08:00 local the day before each upcoming item and on its
  /// day. Times already past are skipped, so overdue items get none.
  static List<Map<String, dynamic>> reminders(List<Map<String, dynamic>> items,
      {required DateTime now}) {
    final out = <Map<String, dynamic>>[];
    for (final it in items) {
      final day = it['day'] as DateTime;
      for (final offset in const [1, 0]) {
        final at =
            DateTime(day.year, day.month, day.day - offset, reminderHour);
        if (!at.isAfter(now)) continue;
        out.add({
          'at': at,
          'title': it['title'],
          'key': '${it['uid']}:$offset',
          'body': offset == 1 ? 'يُستحق غداً' : 'يُستحق اليوم'
        });
      }
    }
    out.sort((a, b) => (a['at'] as DateTime).compareTo(b['at'] as DateTime));
    return [
      for (var i = 0; i < out.length && i < maxReminders; i++)
        {...out[i], 'id': reminderIdBase + i},
    ];
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _ymd(DateTime d) => '${d.year}${_two(d.month)}${_two(d.day)}';

  static String _escape(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\n', '\\n');

  /// Folds a line at 75 octets (RFC 5545): continuation lines start with a space.
  static String fold(String line) {
    final out = StringBuffer();
    var bytes = 0;
    var first = true;
    for (final rune in line.runes) {
      final ch = String.fromCharCode(rune);
      final len = utf8.encode(ch).length;
      final limit = first ? 75 : 74;
      if (bytes + len > limit) {
        out.write('\r\n ');
        bytes = 0;
        first = false;
      }
      out.write(ch);
      bytes += len;
    }
    return out.toString();
  }

  static const _prefix = {
    'project': 'مشروع: ',
    'milestone': 'مرحلة: ',
    'task': 'مهمة: '
  };

  /// All-day events, one per item, in an iCalendar (.ics) file.
  static String toIcs(List<Map<String, dynamic>> items,
      {required DateTime now}) {
    final utc = now.toUtc();
    final stamp =
        '${_ymd(utc)}T${_two(utc.hour)}${_two(utc.minute)}${_two(utc.second)}Z';
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Smart Horizons//Projects//AR',
      'CALSCALE:GREGORIAN',
    ];
    for (final it in items) {
      final day = it['day'] as DateTime;
      final next = DateTime(day.year, day.month, day.day + 1);
      lines.addAll([
        'BEGIN:VEVENT',
        'UID:${it['uid']}@smart-horizons',
        'DTSTAMP:$stamp',
        'DTSTART;VALUE=DATE:${_ymd(day)}',
        'DTEND;VALUE=DATE:${_ymd(next)}',
        'SUMMARY:${_escape('${_prefix[it['kind']] ?? ''}${it['title']}')}',
        'END:VEVENT',
      ]);
    }
    lines.add('END:VCALENDAR');
    return lines.map(fold).join('\r\n');
  }
}
