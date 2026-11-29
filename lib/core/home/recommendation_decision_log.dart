/// Bounded, locally persisted audit of explicit recommendation decisions.
class RecommendationDecisionLog {
  static List<Map<String, dynamic>> normalize(Object? raw) {
    if (raw is! List) return [];
    final output = <Map<String, dynamic>>[];
    for (final item in raw.reversed) {
      if (item is! Map) continue;
      final action = item['action'];
      final key = item['key'];
      final timestamp = item['at'];
      if (!const {'accepted', 'scheduled', 'dismissed', 'postponed'}
              .contains(action) ||
          key is! String ||
          key.isEmpty ||
          key.length > 160 ||
          timestamp is! String ||
          DateTime.tryParse(timestamp) == null) {
        continue;
      }
      output.add({
        'action': action,
        'key': key,
        'at': timestamp,
        'reason': item['reason'] is String
            ? (item['reason'] as String).substring(
                0,
                (item['reason'] as String).length > 200
                    ? 200
                    : (item['reason'] as String).length)
            : ''
      });
      if (output.length >= 250) break;
    }
    return output.reversed.toList();
  }

  static List<Map<String, dynamic>> append(Object? current,
          {required String action,
          required String key,
          required DateTime at,
          String reason = ''}) =>
      normalize([
        ...normalize(current),
        {
          'action': action,
          'key': key,
          'at': at.toUtc().toIso8601String(),
          'reason': reason
        }
      ]);
}
