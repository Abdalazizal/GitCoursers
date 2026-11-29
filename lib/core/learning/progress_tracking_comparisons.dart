import '../export/safe_csv.dart';
import 'recent_activity.dart';

/// Read-only breakdowns based on the exact same lesson records as the dashboard.
class ProgressTrackingComparisons {
  static List<Map<String, dynamic>> byGroup({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required int level,
  }) {
    if (level != 1 && level != 2 && level != 4) {
      throw const FormatException('Unsupported group level');
    }
    final states = <String, Map<String, dynamic>>{};
    for (final row in progress) {
      final id = row['id']?.toString() ?? '';
      if (id.isNotEmpty) states[id] = row;
    }
    final groups = <String, List<int>>{};
    for (final node in nodes) {
      if (node['level'] != 5) continue;
      final id = node['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final group =
          RecentActivity.ancestorAtLevel(id, nodes, level) ?? 'غير مصنف';
      final counts = groups.putIfAbsent(group, () => [0, 0, 0]);
      counts[0]++;
      if (states[id]?['status'] == 2) counts[1]++;
      if (states[id]?['status'] == 1) counts[2]++;
    }
    final result = <Map<String, dynamic>>[];
    for (final entry in groups.entries) {
      final counts = entry.value;
      result.add({
        'name': entry.key,
        'total': counts[0],
        'done': counts[1],
        'active': counts[2],
        'percent': (counts[1] * 100 / counts[0]).round()
      });
    }
    result.sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
    return result;
  }

  static String csv(
      {required DateTime start,
      required DateTime end,
      required List<Map<String, dynamic>> groups,
      required String dimension}) {
    if (end.isBefore(start)) throw const FormatException('Invalid time range');
    String cell(Object? value) => SafeCsv.cell(value);
    final lines = <List<Object?>>[
      ['dimension', dimension],
      ['start', start.toUtc().toIso8601String()],
      ['end', end.toUtc().toIso8601String()],
      ['group', 'total', 'done', 'active', 'percent'],
      for (final row in groups)
        [row['name'], row['total'], row['done'], row['active'], row['percent']],
    ];
    return '\uFEFF${lines.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
