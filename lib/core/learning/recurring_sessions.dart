import 'study_planner.dart';

/// Expand recurrence templates while preserving per-occurrence edits and completion.
/// An occurrence is identified by its original scheduled local date/time, not by
/// its edited start time, so moving it does not break its identity.
class RecurringSessions {
  static const modes = ['none', 'daily', 'weekly'];

  static String occurrenceKey(
          Map<String, dynamic> session, DateTime originalStart) =>
      '${session['id']}@${originalStart.toIso8601String()}';

  static List<Map<String, dynamic>> expand(
      List<Map<String, dynamic>> sessions, DateTime from, DateTime until,
      {int maxOccurrences = 500}) {
    final result = <Map<String, dynamic>>[];
    for (final session in sessions) {
      if (!StudyPlanner.validSession(session) || session['done'] == true) {
        continue;
      }
      final start = StudyPlanner.parseTime(session['startsAt'])!;
      final mode =
          modes.contains(session['repeat']) ? session['repeat'] : 'none';
      final repeatUntil = StudyPlanner.parseTime(session['repeatUntil']);
      if (mode == 'none') {
        if (!start.isBefore(from) && !start.isAfter(until)) {
          result.add({...session});
        }
        continue;
      }
      final overrides = session['occurrences'] is Map
          ? Map<String, dynamic>.from(session['occurrences'] as Map)
          : <String, dynamic>{};
      final step = mode == 'daily' ? 1 : 7;
      for (var n = 0; n < maxOccurrences; n++) {
        final date = DateTime(start.year, start.month, start.day + n * step,
            start.hour, start.minute, start.second);
        if (date.isAfter(until.add(const Duration(days: 31))) ||
            (repeatUntil != null && date.isAfter(repeatUntil))) {
          break;
        }
        final key = occurrenceKey(session, date);
        final override = overrides[key] is Map
            ? Map<String, dynamic>.from(overrides[key] as Map)
            : <String, dynamic>{};
        if (override['cancelled'] == true || override['done'] == true) continue;
        final actualStart =
            StudyPlanner.parseTime(override['startsAt']) ?? date;
        if (actualStart.isBefore(from) || actualStart.isAfter(until)) continue;
        result.add({
          ...session,
          ...override,
          'id': key,
          'seriesId': session['id'],
          'occurrenceKey': key,
          'startsAt': actualStart.toIso8601String()
        });
      }
    }
    result.sort((a, b) => StudyPlanner.parseTime(a['startsAt'])!
        .compareTo(StudyPlanner.parseTime(b['startsAt'])!));
    return result;
  }

  /// Completed/cancelled occurrences are hidden from the active calendar, but
  /// remain available here for restoration. Only stored exceptions are listed.
  static List<Map<String, dynamic>> archived(
      List<Map<String, dynamic>> sessions) {
    final items = <Map<String, dynamic>>[];
    for (final series in sessions) {
      if (series['occurrences'] is! Map) continue;
      final exceptions =
          Map<String, dynamic>.from(series['occurrences'] as Map);
      for (final entry in exceptions.entries) {
        if (entry.value is! Map) continue;
        final change = Map<String, dynamic>.from(entry.value as Map);
        if (change['done'] != true && change['cancelled'] != true) continue;
        final original = entry.key.split('@');
        if (original.length < 2) continue;
        final date = StudyPlanner.parseTime(original.sublist(1).join('@'));
        if (date == null) continue;
        items.add({
          'seriesId': series['id'],
          'occurrenceKey': entry.key,
          'title': change['title'] ?? series['title'],
          'startsAt': change['startsAt'] ?? date.toIso8601String(),
          'done': change['done'] == true,
          'cancelled': change['cancelled'] == true,
        });
      }
    }
    items.sort((a, b) => (StudyPlanner.parseTime(b['startsAt']) ??
            DateTime(1970))
        .compareTo(StudyPlanner.parseTime(a['startsAt']) ?? DateTime(1970)));
    return items;
  }

  /// Restore an individual occurrence without altering the rest of its series.
  static Map<String, dynamic> restoreOccurrence(
      Map<String, dynamic> series, String key) {
    final occurrences = series['occurrences'] is Map
        ? Map<String, dynamic>.from(series['occurrences'] as Map)
        : <String, dynamic>{};
    if (occurrences[key] is! Map) return series;
    final change = Map<String, dynamic>.from(occurrences[key] as Map);
    change.remove('done');
    change.remove('cancelled');
    if (change.isEmpty) {
      occurrences.remove(key);
    } else {
      occurrences[key] = change;
    }
    return {...series, 'occurrences': occurrences};
  }

  static Map<String, int> progress(
      List<Map<String, dynamic>> sessions, DateTime from, DateTime until) {
    final active = expand(sessions, from, until).length;
    final archivedInRange = archived(sessions).where((entry) {
      final date = StudyPlanner.parseTime(entry['startsAt']);
      return date != null && !date.isBefore(from) && !date.isAfter(until);
    }).toList();
    final completed = archivedInRange.where((e) => e['done'] == true).length;
    final cancelled =
        archivedInRange.where((e) => e['cancelled'] == true).length;
    return {
      'scheduled': active + completed + cancelled,
      'completed': completed,
      'cancelled': cancelled,
      'pending': active
    };
  }

  static Map<String, dynamic> updateOccurrence(
      Map<String, dynamic> series, String key, Map<String, dynamic> change) {
    final occurrences = series['occurrences'] is Map
        ? Map<String, dynamic>.from(series['occurrences'] as Map)
        : <String, dynamic>{};
    final previous = occurrences[key] is Map
        ? Map<String, dynamic>.from(occurrences[key] as Map)
        : <String, dynamic>{};
    occurrences[key] = {...previous, ...change};
    return {...series, 'occurrences': occurrences};
  }
}
