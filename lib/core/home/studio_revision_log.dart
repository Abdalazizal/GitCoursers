/// Bounded local activity trail for the card designer. This is a UX record,
/// not a tamper-proof server audit or a persistent snapshot/rollback system.
class StudioRevisionLog {
  static const maxEntries = 40;
  static const categories = <String>{
    'cards',
    'layout',
    'appearance',
    'canvas',
    'mixed'
  };
  static const actions = <String>{'edit', 'undo_redo'};

  static List<Map<String, dynamic>> normalize(Object? raw) {
    if (raw is! List) return [];
    final output = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final id = item['id'];
      final when = item['at'];
      final action = item['action'];
      final category = item['category'];
      if (id is! String ||
          !RegExp(r'^sr_[0-9]{1,18}$').hasMatch(id) ||
          seen.contains(id) ||
          when is! String ||
          when.length > 40 ||
          DateTime.tryParse(when) == null ||
          !actions.contains(action) ||
          !categories.contains(category)) {
        continue;
      }
      seen.add(id);
      output
          .add({'id': id, 'at': when, 'action': action, 'category': category});
    }
    return output.length <= maxEntries
        ? output
        : output.sublist(output.length - maxEntries);
  }

  static List<Map<String, dynamic>> append(
    Object? raw, {
    required DateTime timestamp,
    required String category,
    bool replay = false,
  }) {
    final records = normalize(raw);
    if (!categories.contains(category)) return records;
    // Keep identifiers unique even for operations in the same microsecond.
    var serial = timestamp.microsecondsSinceEpoch;
    while (records.any((e) => e['id'] == 'sr_$serial')) {
      serial++;
    }
    records.add({
      'id': 'sr_$serial',
      'at': timestamp.toIso8601String(),
      'action': replay ? 'undo_redo' : 'edit',
      'category': category
    });
    if (records.length > maxEntries) {
      records.removeRange(0, records.length - maxEntries);
    }
    return records;
  }
}
