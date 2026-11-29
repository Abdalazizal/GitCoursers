/// Local, explicit user decisions about rule-based learning suggestions.
/// Dismissing a suggestion never edits the task, lesson or assessment itself.
class HomeRecommendationControls {
  static const maxDismissals = 64;

  static String key(Map<String, dynamic> row) =>
      '${row['type'] ?? ''}:${row['id'] ?? ''}';

  static List<Map<String, dynamic>> normalize(Object? value) {
    if (value is! List) return [];
    final seen = <String>{};
    final result = <Map<String, dynamic>>[];
    for (final item in value.reversed) {
      if (item is! Map) continue;
      final id = item['key'];
      final expires = item['until'];
      final instant = expires is String ? DateTime.tryParse(expires) : null;
      if (id is! String ||
          id.length > 160 ||
          !RegExp(r'^(task|lesson|assessment):.+$').hasMatch(id) ||
          instant == null ||
          !instant.isUtc ||
          !seen.add(id)) {
        continue;
      }
      result.add({'key': id, 'until': instant.toIso8601String()});
      if (result.length == maxDismissals) break;
    }
    return result.reversed.toList();
  }

  static List<Map<String, dynamic>> visible(
      List<Map<String, dynamic>> suggestions,
      Object? dismissals,
      DateTime now) {
    final active = {
      for (final row in normalize(dismissals))
        if (DateTime.parse(row['until'] as String).isAfter(now.toUtc()))
          row['key'] as String
    };
    return suggestions.where((row) => !active.contains(key(row))).toList();
  }

  /// 1-30 days to avoid a permanent hidden homework priority.
  static List<Map<String, dynamic>> dismiss(
      Object? current, Map<String, dynamic> suggestion, DateTime now,
      {int days = 1}) {
    if (days < 1 ||
        days > 30 ||
        !RegExp(r'^(task|lesson|assessment):.+$').hasMatch(key(suggestion))) {
      throw const FormatException('Invalid suggestion dismissal');
    }
    final k = key(suggestion);
    final old = normalize(current).where((item) => item['key'] != k).toList();
    return normalize([
      ...old,
      {
        'key': k,
        'until': now.toUtc().add(Duration(days: days)).toIso8601String(),
      }
    ]);
  }
}
