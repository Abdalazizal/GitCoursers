/// Pure reminder rules. Calendar records remain compatible with every V4.03
/// event: older events that do not have a reminderMinutes property are silent.
class CalendarReminderRules {
  const CalendarReminderRules._();

  static const choices = <int, String>{
    0: 'عند الموعد',
    5: 'قبل 5 دقائق',
    15: 'قبل 15 دقيقة',
    30: 'قبل 30 دقيقة',
    60: 'قبل ساعة',
    1440: 'قبل يوم',
  };

  static bool valid(Object? value) {
    if (value == null) return true; // Legacy event without reminders.
    if (value is! List || value.length > 3) return false;
    final values = <int>{};
    for (final minute in value) {
      if (minute is! int ||
          !choices.containsKey(minute) ||
          !values.add(minute)) {
        return false;
      }
    }
    return true;
  }

  /// Exact reminder offsets in seconds. Older minute-based records remain readable.
  static List<int> offsetsSeconds(Map<String, dynamic> event) {
    final raw = event['reminderSeconds'];
    if (raw != null) {
      if (!validSeconds(raw)) return const [];
      return raw.cast<int>().toList()..sort();
    }
    return offsets(event).map((m) => m * 60).toList();
  }

  static bool validSeconds(Object? value) {
    if (value == null) return true;
    if (value is! List || value.length > 3) return false;
    final unique = <int>{};
    for (final offset in value) {
      if (offset is! int ||
          offset < 0 ||
          offset > 86400 ||
          !unique.add(offset)) {
        return false;
      }
    }
    return true;
  }

  static List<int> offsets(Map<String, dynamic> event) {
    final raw = event['reminderMinutes'];
    if (!valid(raw) || raw is! List) return const [];
    return raw.cast<int>().toList()..sort();
  }

  /// Returns appointments/offsets inside a bounded reminder window.
  /// No notifications are delivered here: this is deterministic scheduling data.
  static List<CalendarReminder> upcoming(
      List<Map<String, dynamic>> occurrences, DateTime now,
      {int maxCount = 40, int? horizonDays}) {
    if (maxCount <= 0 || (horizonDays != null && horizonDays <= 0)) {
      return const [];
    }
    final until = horizonDays == null
        ? null
        : now.toUtc().add(Duration(days: horizonDays));
    final result = <CalendarReminder>[];
    for (final occurrence in occurrences) {
      if (occurrence['archived'] == true ||
          occurrence['status'] != 'scheduled') {
        continue;
      }
      final id = occurrence['id'];
      if (id is! String) continue;
      final start = DateTime.tryParse(
          (occurrence['instanceStartUtc'] ?? occurrence['startUtc'])
                  ?.toString() ??
              '');
      if (start == null) continue;
      for (final seconds in offsetsSeconds(occurrence)) {
        final time = start.subtract(Duration(seconds: seconds));
        if (time.isAfter(now) &&
            (until == null || !time.toUtc().isAfter(until))) {
          result.add(CalendarReminder(
              eventId: id,
              occurrenceUtc: start.toUtc(),
              notifyAtUtc: time.toUtc(),
              title: occurrence['title']?.toString() ?? '',
              minutesBefore: (seconds + 59) ~/ 60,
              secondsBefore: seconds));
        }
      }
    }
    result.sort((a, b) => a.notifyAtUtc.compareTo(b.notifyAtUtc));
    // Some recurring events may create many entries; never schedule unlimited
    // native notifications or let far-future reminders displace near ones.
    final unique = <String>{};
    return result.where((r) => unique.add(r.identity)).take(maxCount).toList();
  }
}

class CalendarReminder {
  const CalendarReminder(
      {required this.eventId,
      required this.occurrenceUtc,
      required this.notifyAtUtc,
      required this.title,
      required this.minutesBefore,
      int? secondsBefore})
      : secondsBefore = secondsBefore ?? minutesBefore * 60;
  final String eventId;
  final DateTime occurrenceUtc;
  final DateTime notifyAtUtc;
  final String title;
  final int minutesBefore;
  final int secondsBefore;
  String get identity =>
      '$eventId|${occurrenceUtc.toIso8601String()}|$secondsBefore';
}
