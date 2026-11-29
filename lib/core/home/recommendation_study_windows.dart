/// Local, minute-precision availability. Legacy one-window/day settings remain readable.
class RecommendationStudyWindows {
  static Map<String, dynamic> normalize(Object? raw) {
    if (raw is! Map) return {};
    final result = <String, dynamic>{};
    for (var day = 1; day <= 7; day++) {
      final value = raw['$day'];
      final periods = _periods(value);
      if (periods.isNotEmpty) result['$day'] = {'periods': periods};
    }
    return result;
  }

  static List<Map<String, int>> _periods(Object? raw) {
    final entries = raw is List
        ? raw
        : raw is Map && raw['periods'] is List
            ? raw['periods'] as List
            : raw is Map
                ? [raw]
                : const [];
    final result = <Map<String, int>>[];
    for (final value in entries) {
      if (value is! Map) continue;
      final start = value['start'];
      final end = value['end'];
      if (start is! int ||
          end is! int ||
          start < 0 ||
          start >= 1440 ||
          end > 1440 ||
          end <= start) {
        continue;
      }
      result.add({'start': start, 'end': end});
    }
    result.sort((a, b) => a['start']!.compareTo(b['start']!));
    for (var i = 1; i < result.length; i++) {
      if (result[i]['start']! < result[i - 1]['end']!) return [];
    }
    return result.take(12).toList();
  }

  static Map<String, dynamic> normalizeExceptions(Object? raw) {
    if (raw is! Map) return {};
    final result = <String, dynamic>{};
    for (final entry in raw.entries) {
      final key = entry.key.toString();
      final date = DateTime.tryParse(key);
      if (date == null ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key) ||
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}' !=
              key) {
        continue;
      }
      if (entry.value == 'off') {
        result[key] = 'off';
        continue;
      }
      final periods = _periods(entry.value);
      if (periods.isNotEmpty) result[key] = {'periods': periods};
      if (result.length >= 366) break;
    }
    return result;
  }

  static List<Map<String, int>> periods(
    DateTime day,
    Object? raw, {
    Object? exceptions,
    int defaultOpeningHour = 8,
    int defaultClosingHour = 21,
  }) {
    final key =
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final special = normalizeExceptions(exceptions)[key];
    if (special == 'off') return [];
    if (special != null) return _periods(special);
    final item = normalize(raw)['${day.weekday}'];
    if (item != null) return _periods(item);
    return [
      {'start': defaultOpeningHour * 60, 'end': defaultClosingHour * 60}
    ];
  }

  static ({int start, int end}) window(
    DateTime day,
    Object? raw, {
    int defaultOpeningHour = 8,
    int defaultClosingHour = 21,
  }) {
    final slots = periods(day, raw,
        defaultOpeningHour: defaultOpeningHour,
        defaultClosingHour: defaultClosingHour);
    return slots.isEmpty
        ? (start: 0, end: 0)
        : (start: slots.first['start']!, end: slots.last['end']!);
  }
}
