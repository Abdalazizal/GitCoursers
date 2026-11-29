/// Pure notification preferences shared by the planner and its scheduler.
class NotificationPreferences {
  static const categories = ['study', 'review', 'exam'];

  static Map<String, dynamic> defaults() => {
        'study': true,
        'review': true,
        'exam': true,
        'reviewHour': 18,
        'reviewMinute': 0,
        'quietEnabled': false,
        'quietStart': 22 * 60,
        'quietEnd': 7 * 60,
      };

  static Map<String, dynamic> normalize(Map<String, dynamic>? raw) {
    final result = defaults();
    if (raw == null) return result;
    for (final category in categories) {
      if (raw[category] is bool) result[category] = raw[category];
    }
    if (raw['quietEnabled'] is bool) {
      result['quietEnabled'] = raw['quietEnabled'];
    }
    for (final key in ['quietStart', 'quietEnd']) {
      final value = raw[key];
      if (value is int && value >= 0 && value < 1440) result[key] = value;
    }
    for (final key in ['reviewHour', 'reviewMinute']) {
      final value = raw[key];
      if (value is int &&
          value >= 0 &&
          value < (key == 'reviewHour' ? 24 : 60)) {
        result[key] = value;
      }
    }
    return result;
  }

  /// Returns the first permissible time, moving a reminder out of quiet hours.
  /// A zero-length interval disables quiet hours.
  static DateTime applyQuietHours(
      DateTime when, Map<String, dynamic> settings) {
    final prefs = normalize(settings);
    if (prefs['quietEnabled'] != true) return when;
    final start = prefs['quietStart'] as int;
    final end = prefs['quietEnd'] as int;
    if (start == end) return when;
    final minute = when.hour * 60 + when.minute;
    final within = start < end
        ? minute >= start && minute < end
        : minute >= start || minute < end;
    if (!within) return when;
    final dayOffset = start > end && minute >= start ? 1 : 0;
    return DateTime(
        when.year, when.month, when.day + dayOffset, end ~/ 60, end % 60);
  }

  static String clock(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
}
