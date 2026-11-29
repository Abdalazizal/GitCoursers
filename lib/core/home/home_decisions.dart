import 'home_goals.dart';
import 'home_hub.dart';
import '../learning/study_duration.dart';

/// Explainable context adjustment: goals increase the priority of matching
/// tasks/lessons but never imply an automatic decision, completion or AI model.
class HomeDecisions {
  static List<Map<String, dynamic>> withGoals({
    required List<Map<String, dynamic>> ranked,
    required List<Map<String, dynamic>> goals,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> focus,
    required List<Map<String, dynamic>> assessments,
    required DateTime now,
  }) {
    if (HomeGoals.validate(goals).isNotEmpty) {
      return ranked.map((r) => Map<String, dynamic>.from(r)).toList();
    }
    final active = goals.where((g) => g['archived'] != true);
    final boosts = <String, int>{};
    final explanations = <String, String>{};
    for (final goal in active) {
      final stats = HomeGoals.measure(goal,
          tasks: tasks,
          progress: progress,
          focus: focus,
          assessments: assessments,
          now: now);
      if (stats['atRisk'] != true) continue;
      final metric = goal['metric'];
      final type = metric == 'tasks'
          ? 'task'
          : metric == 'lessons'
              ? 'lesson'
              : null;
      if (type == null) continue;
      final delta = (stats['daysLeft'] as int) <= 2 ? 25 : 12;
      if (delta > (boosts[type] ?? 0)) {
        boosts[type] = delta;
        explanations[type] = 'الهدف «${goal['title']}» يتطلب وتيرة أعلى';
      }
    }
    final entries = <Map<String, dynamic>>[];
    for (var i = 0; i < ranked.length; i++) {
      final original = ranked[i];
      final type = original['type']?.toString() ?? '';
      final score = original['score'] is int ? original['score'] as int : 0;
      final boost = boosts[type] ?? 0;
      entries.add({
        ...original,
        'score': score + boost,
        'goalBoost': boost,
        'reason': '${original['reason'] ?? ''}'
            '${boost > 0 ? ' • ${explanations[type]}' : ''}',
        '_rank': i
      });
    }
    entries.sort((a, b) {
      final score = (b['score'] as int).compareTo(a['score'] as int);
      return score == 0
          ? (a['_rank'] as int).compareTo(b['_rank'] as int)
          : score;
    });
    for (final row in entries) {
      row.remove('_rank');
    }
    return entries;
  }

  /// Simple capacity warning for upcoming uncompleted tasks, not a forecast of
  /// real performance or a claim about the student's learning abilities.
  static Map<String, dynamic> capacity({
    required List<Map<String, dynamic>> tasks,
    required int dailyMinutes,
    required DateTime now,
    int horizonDays = 7,
  }) {
    if (dailyMinutes < 5 ||
        dailyMinutes > 480 ||
        horizonDays < 1 ||
        horizonDays > 90) {
      throw const FormatException('Invalid capacity settings');
    }
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(Duration(days: horizonDays - 1));
    var dueTasks = 0;
    var requiredSeconds = 0;
    for (final t in tasks) {
      if (t['done'] == true) continue;
      final date = HomeHub.validDate(t['date']);
      if (date == null || date.isAfter(end)) {
        continue; // Overdue tasks count too.
      }
      final estimate = StudyDuration.seconds(t);
      if (estimate <= 0 || estimate > 28800) continue;
      requiredSeconds += estimate;
      dueTasks++;
    }
    final capacitySeconds = dailyMinutes * horizonDays * 60;
    final excessSeconds =
        (requiredSeconds - capacitySeconds).clamp(0, requiredSeconds).toInt();
    return {
      'tasks': dueTasks,
      'requiredSeconds': requiredSeconds,
      'requiredMinutes': StudyDuration.roundedMinutes(requiredSeconds),
      'availableSeconds': capacitySeconds,
      'availableMinutes': dailyMinutes * horizonDays,
      'overloaded': requiredSeconds > capacitySeconds,
      'excessSeconds': excessSeconds,
      'excessMinutes': StudyDuration.roundedMinutes(excessSeconds)
    };
  }
}
