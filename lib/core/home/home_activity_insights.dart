import '../export/safe_csv.dart';

/// Deterministic, privacy-safe analytics for already filtered activity events.
/// The caller must apply assessment masking before passing records here.
class HomeActivityInsights {
  static DateTime? instant(Map<String, dynamic> event) =>
      DateTime.tryParse(event['timestamp']?.toString() ?? '');

  static String day(DateTime date) {
    final local = date.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  static Map<String, int> quality(List<Map<String, dynamic>> events) {
    var invalid = 0;
    var missingSource = 0;
    var missingPractice = 0;
    var future = 0;
    final now = DateTime.now();
    for (final e in events) {
      final time = instant(e);
      if (time == null) {
        invalid++;
      } else if (time.isAfter(now)) {
        future++;
      }
      if ((e['entityId']?.toString() ?? '').isEmpty) missingSource++;
      if ((e['practiceAt']?.toString() ?? '').isEmpty) missingPractice++;
    }
    return {
      'invalidTimestamp': invalid,
      'missingSourceId': missingSource,
      'missingPracticeAt': missingPractice,
      'futureTimestamp': future
    };
  }

  /// Counts events in half-open instant intervals, avoiding double counting
  /// at the comparison boundary. These are activity counts, not study hours.
  static Map<String, int> compare(
    List<Map<String, dynamic>> events, {
    required DateTime start,
    required DateTime end,
  }) {
    if (!end.isAfter(start)) throw ArgumentError('End must be after start');
    final span = end.difference(start);
    final previousStart = start.subtract(span);
    var current = 0;
    var previous = 0;
    for (final event in events) {
      final time = instant(event);
      if (time == null) continue;
      if (!time.isBefore(start) && time.isBefore(end)) current++;
      if (!time.isBefore(previousStart) && time.isBefore(start)) previous++;
    }
    return {
      'current': current,
      'previous': previous,
      'difference': current - previous
    };
  }

  /// Calendar-day activity continuity, not proof of attendance or mastery.
  static int streak(List<Map<String, dynamic>> events, DateTime now) {
    final days = {
      for (final e in events)
        if (instant(e) case final DateTime t) day(t)
    };
    var cursor = DateTime(now.year, now.month, now.day);
    if (!days.contains(day(cursor))) {
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    var count = 0;
    while (days.contains(day(cursor))) {
      count++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    return count;
  }

  static Map<String, int> byWeek(List<Map<String, dynamic>> events) {
    final result = <String, int>{};
    for (final event in events) {
      final t = instant(event)?.toLocal();
      if (t == null) continue;
      final monday = DateTime(t.year, t.month, t.day - (t.weekday - 1));
      final key = day(monday);
      result[key] = (result[key] ?? 0) + 1;
    }
    return result;
  }

  /// Monthly aggregation uses local calendar boundaries (not 30-day approximations).
  static Map<String, int> byMonth(List<Map<String, dynamic>> events) {
    final result = <String, int>{};
    for (final event in events) {
      final t = instant(event)?.toLocal();
      if (t == null) continue;
      final key =
          '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}';
      result[key] = (result[key] ?? 0) + 1;
    }
    return result;
  }

  /// Explicit local-day interval, inclusive of both selected dates.
  static List<Map<String, dynamic>> inDateRange(
    List<Map<String, dynamic>> events, {
    required DateTime from,
    required DateTime through,
  }) {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(through.year, through.month, through.day + 1);
    if (!end.isAfter(start)) throw ArgumentError('Invalid date range');
    return events.where((event) {
      final t = instant(event)?.toLocal();
      return t != null && !t.isBefore(start) && t.isBefore(end);
    }).toList();
  }

  /// Missing days strictly between observed activity dates. No inference about attendance.
  static List<Map<String, dynamic>> gaps(List<Map<String, dynamic>> events,
      {int limit = 24}) {
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    final days = <DateTime>{};
    for (final event in events) {
      final t = instant(event)?.toLocal();
      if (t != null) days.add(DateTime(t.year, t.month, t.day));
    }
    final ordered = days.toList()..sort();
    final result = <Map<String, dynamic>>[];
    for (var i = 1; i < ordered.length; i++) {
      final start = ordered[i - 1].add(const Duration(days: 1));
      final end = ordered[i].subtract(const Duration(days: 1));
      // Calendar arithmetic avoids DST 23/25-hour days.
      final count = DateTime.utc(end.year, end.month, end.day)
              .difference(DateTime.utc(start.year, start.month, start.day))
              .inDays +
          1;
      if (count > 0) {
        result.add({'from': day(start), 'through': day(end), 'days': count});
      }
    }
    result.sort((a, b) => (b['days'] as int).compareTo(a['days'] as int));
    return result.take(limit).toList();
  }

  static String monthlyCsv(List<Map<String, dynamic>> events) {
    final counts = byMonth(events);
    final months = counts.keys.toList()..sort();
    return '\uFEFFmonth,event_count\r\n${months.map((m) => '$m,${counts[m]}').join('\r\n')}\r\n';
  }

  static String reportCsv(List<Map<String, dynamic>> events) {
    String cell(Object? value) => SafeCsv.cell(value, singleLine: true);
    final days = <String, int>{};
    final types = <String, int>{};
    for (final e in events) {
      final date = instant(e);
      if (date != null) {
        final key = day(date);
        days[key] = (days[key] ?? 0) + 1;
      }
      final type = e['type']?.toString() ?? 'other';
      types[type] = (types[type] ?? 0) + 1;
    }
    final lines = <String>['section,key,count'];
    for (final key in (days.keys.toList()..sort())) {
      lines.add(['day', key, days[key]].map(cell).join(','));
    }
    for (final key in (types.keys.toList()..sort())) {
      lines.add(['type', key, types[key]].map(cell).join(','));
    }
    return '\uFEFF${lines.join('\r\n')}\r\n';
  }
}
