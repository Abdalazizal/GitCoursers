/// Offline, deterministic visibility rules for the home card designer.
/// Rules only hide existing cards; they never grant access to protected data.
class HomeCardVisibility {
  static Map<String, dynamic> normalize(Object? raw, Iterable<String> allowed) {
    if (raw is! Map) return {};
    final result = <String, dynamic>{};
    final ids = allowed.toSet();
    for (final entry in raw.entries) {
      if (entry.key is! String ||
          !ids.contains(entry.key) ||
          entry.value is! Map) {
        continue;
      }
      final value = entry.value as Map;
      final start = value['startMinute'];
      final end = value['endMinute'];
      final days = value['weekdays'];
      if (start is! int ||
          end is! int ||
          start < 0 ||
          end > 1440 ||
          start > 1439 ||
          end < 0 ||
          start == end ||
          days is! List ||
          days.isEmpty ||
          days.length > 7 ||
          days.any((d) => d is! int || d < 1 || d > 7)) {
        continue;
      }
      final from = value['fromDate'];
      final until = value['untilDate'];
      bool validDate(Object? date) =>
          date == null ||
          (date is String &&
              RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) &&
              DateTime.tryParse(date) != null &&
              DateTime.parse(date).toIso8601String().substring(0, 10) == date);
      if (!validDate(from) ||
          !validDate(until) ||
          (from is String && until is String && from.compareTo(until) > 0)) {
        continue;
      }
      result[entry.key as String] = <String, dynamic>{
        if (from is String) 'fromDate': from,
        if (until is String) 'untilDate': until,
        'enabled': value['enabled'] == true,
        'startMinute': start,
        'endMinute': end,
        'weekdays': days.toSet().toList()..sort(),
      };
    }
    return result;
  }

  static bool isVisible(Object? raw, String id, DateTime now) {
    if (raw is! Map || raw[id] is! Map) return true;
    final rule = raw[id] as Map;
    if (rule['enabled'] != true) return true;
    final days = rule['weekdays'];
    final start = rule['startMinute'];
    final end = rule['endMinute'];
    if (days is! List || start is! int || end is! int) return true;
    final today =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    if (rule['fromDate'] is String &&
        today.compareTo(rule['fromDate'] as String) < 0) {
      return false;
    }
    if (rule['untilDate'] is String &&
        today.compareTo(rule['untilDate'] as String) > 0) {
      return false;
    }
    final minute = now.hour * 60 + now.minute;
    if (start < end) {
      return days.contains(now.weekday) && minute >= start && minute < end;
    }
    // Overnight windows belong to the day on which the window begins.
    final previousWeekday = now.weekday == 1 ? 7 : now.weekday - 1;
    return (minute >= start && days.contains(now.weekday)) ||
        (minute < end && days.contains(previousWeekday));
  }
}
