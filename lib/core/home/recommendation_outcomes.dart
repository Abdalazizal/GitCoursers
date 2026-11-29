import '../export/safe_csv.dart';
import 'recommendation_decision_log.dart';

/// Descriptive outcome statistics only: observed completion is not a causal effect.
class RecommendationOutcomes {
  static String _day(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static Map<String, int> summary(Object? decisions,
      List<Map<String, dynamic>> tasks, DateTime start, DateTime end) {
    if (end.isBefore(start)) throw ArgumentError('Invalid period');
    final actions = <String, int>{
      'accepted': 0,
      'scheduled': 0,
      'dismissed': 0,
      'postponed': 0,
      'completed': 0,
      'open': 0
    };
    for (final item in RecommendationDecisionLog.normalize(decisions)) {
      final date = DateTime.tryParse(item['at']?.toString() ?? '')?.toLocal();
      if (date == null || date.isBefore(start) || !date.isBefore(end)) continue;
      final action = item['action']?.toString();
      if (action != null && actions.containsKey(action)) {
        actions[action] = actions[action]! + 1;
      }
    }
    for (final task in tasks) {
      if (task['source'] != 'home_recommendation') continue;
      final day = DateTime.tryParse(task['date']?.toString() ?? '');
      if (day == null ||
          day.isBefore(DateTime(start.year, start.month, start.day)) ||
          !day.isBefore(DateTime(end.year, end.month, end.day))) {
        continue;
      }
      final key = task['done'] == true ? 'completed' : 'open';
      actions[key] = actions[key]! + 1;
    }
    return actions;
  }

  static List<Map<String, dynamic>> periods(
      Object? decisions, List<Map<String, dynamic>> tasks, DateTime now,
      {bool monthly = false, int count = 6}) {
    if (count < 1 || count > 52) throw ArgumentError('Invalid count');
    final today = DateTime(now.year, now.month, now.day);
    final result = <Map<String, dynamic>>[];
    for (var i = count - 1; i >= 0; i--) {
      final start = monthly
          ? DateTime(today.year, today.month - i, 1)
          : DateTime(
              today.year, today.month, today.day - today.weekday + 1 - i * 7);
      final end = monthly
          ? DateTime(start.year, start.month + 1, 1)
          : start.add(const Duration(days: 7));
      result.add({
        'start': _day(start),
        'end': _day(end),
        ...summary(decisions, tasks, start, end)
      });
    }
    return result;
  }

  /// Completion ratio for recorded recommendations; not a claim of improved learning.
  static double completionRatio(List<Map<String, dynamic>> tasks) {
    final rows =
        tasks.where((t) => t['source'] == 'home_recommendation').toList();
    return rows.isEmpty
        ? 0
        : rows.where((t) => t['done'] == true).length / rows.length;
  }

  /// A bounded, explainable observational adjustment. No outcomes => no adjustment.
  static List<Map<String, dynamic>> adaptiveRank(
      List<Map<String, dynamic>> suggestions, List<Map<String, dynamic>> tasks,
      {int maxAdjustment = 12}) {
    if (maxAdjustment < 0 || maxAdjustment > 20) {
      throw ArgumentError('Invalid adjustment');
    }
    final outcomes = <String, List<bool>>{};
    for (final task in tasks) {
      if (task['source'] != 'home_recommendation') continue;
      final id = task['nodeId']?.toString() ?? '';
      if (id.isEmpty) continue;
      outcomes.putIfAbsent(id, () => []).add(task['done'] == true);
    }
    final result = suggestions.map((row) {
      final copy = Map<String, dynamic>.from(row);
      final history = outcomes[row['id']?.toString()];
      final score = row['score'] is num ? (row['score'] as num).toInt() : 0;
      // Require at least 3 observed recommendations; unfinished tasks may
      // simply be recent, so the adjustment is deliberately small.
      final adjustment = history == null || history.length < 3
          ? 0
          : (((history.where((v) => v).length / history.length) - 0.5) *
                  2 *
                  maxAdjustment)
              .round();
      copy['baseScore'] = score;
      copy['adaptiveAdjustment'] = adjustment;
      copy['score'] = (score + adjustment).clamp(0, 200);
      return copy;
    }).toList();
    result.sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));
    return result;
  }

  static String csv(List<Map<String, dynamic>> rows) {
    String cell(Object? raw) => SafeCsv.cell(raw);
    final output = <String>[
      'period_start,period_end,accepted,scheduled,dismissed,postponed,completed,open'
    ];
    for (final row in rows) {
      output.add([
        'start',
        'end',
        'accepted',
        'scheduled',
        'dismissed',
        'postponed',
        'completed',
        'open'
      ].map((k) => cell(row[k])).join(','));
    }
    return '\uFEFF${output.join('\r\n')}\r\n';
  }
}
