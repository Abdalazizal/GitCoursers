/// Locally stored quick-access buttons of the learner dashboard: their order, optional label and colour,
/// and which ones the learner hid.
///
/// Stored records: {id, position, label?, color?, hidden?}. A record without `hidden` is visible.
/// Upgraders keep the old behaviour: a default shortcut that has no record at all is appended.
/// A default the learner hid keeps its record, so it is not appended again.
class DashboardShortcuts {
  static const key = 'stage3_dashboard_shortcuts';

  /// Screens that existed before. Their order is the upgrade baseline.
  static const defaults = [
    'graph',
    'insights',
    'workspace',
    'performance',
    'progress'
  ];

  /// Actions a learner can add. They do not open a screen of their own.
  static const actions = ['search', 'focus', 'add_task'];
  static const allIds = [...defaults, ...actions];
  static const colors = ['default', 'red', 'orange', 'green', 'blue', 'purple'];
  static const maxLabelLength = 20;

  static bool _known(String? id) => id != null && allIds.contains(id);

  /// Visible ids in saved order. Unknown and duplicate ids are dropped.
  static List<String> order(List<Map<String, dynamic>> records) {
    final result = <String>[];
    for (final record in records) {
      final id = record['id']?.toString();
      if (_known(id) && record['hidden'] != true && !result.contains(id)) {
        result.add(id!);
      }
    }
    final recorded = {
      for (final r in records)
        if (_known(r['id']?.toString())) r['id'].toString()
    };
    for (final id in defaults) {
      if (!recorded.contains(id) && !result.contains(id)) result.add(id);
    }
    return result;
  }

  /// Ids the learner hid. Kept as records so a hidden default is not appended again.
  static Set<String> hiddenIds(List<Map<String, dynamic>> records) => {
        for (final r in records)
          if (_known(r['id']?.toString()) && r['hidden'] == true)
            r['id'].toString(),
      };

  /// Custom label and colour per id. Missing or invalid values fall back to the defaults.
  static Map<String, Map<String, String>> styles(
          List<Map<String, dynamic>> records) =>
      {
        for (final r in records)
          if (_known(r['id']?.toString()))
            r['id'].toString(): {
              'label': cleanLabel(r['label']),
              'color': colors.contains(r['color'])
                  ? r['color'].toString()
                  : 'default',
            },
      };

  /// Trims and caps a label. Returns an empty string when nothing usable is left.
  static String cleanLabel(Object? raw) {
    final text = raw?.toString().trim() ?? '';
    return text.length > maxLabelLength
        ? text.substring(0, maxLabelLength).trim()
        : text;
  }

  /// Moves one shortcut by [delta] places; edges are left unchanged.
  static List<String> move(List<String> current, String id, int delta) {
    final from = current.indexOf(id);
    final to = from + delta;
    final next = List<String>.of(current);
    if (from < 0 || to < 0 || to >= next.length) return next;
    final item = next.removeAt(from);
    next.insert(to, item);
    return next;
  }

  static List<Map<String, dynamic>> encode(List<String> current) => [
        for (var i = 0; i < current.length; i++)
          {'id': current[i], 'position': i}
      ];

  /// Full record list for saving: visible rows with their label and colour, then hidden ids.
  /// Empty labels and the default colour are not stored.
  static List<Map<String, dynamic>> encodeDetailed(
      List<Map<String, dynamic>> visible, Set<String> hidden) {
    final records = <Map<String, dynamic>>[];
    for (var i = 0; i < visible.length; i++) {
      final id = visible[i]['id'] as String;
      final label = cleanLabel(visible[i]['label']);
      final color = colors.contains(visible[i]['color'])
          ? visible[i]['color'] as String
          : 'default';
      records.add({
        'id': id,
        'position': i,
        if (label.isNotEmpty) 'label': label,
        if (color != 'default') 'color': color,
      });
    }
    var position = visible.length;
    for (final id in hidden) {
      if (!_known(id) || visible.any((r) => r['id'] == id)) continue;
      records.add({'id': id, 'position': position++, 'hidden': true});
    }
    return records;
  }
}
