import 'spaced_review.dart';

/// Read-only dashboard calculations; alerts are displayed inside the app only.
class ProgressDashboard {
  static const settingsKey = 'stage3_dashboard_settings';
  static DateTime? date(dynamic value) =>
      DateTime.tryParse(value?.toString() ?? '');
  static int dueCount(List<Map<String, dynamic>> questions,
          List<Map<String, dynamic>> states, DateTime now) =>
      SpacedReview.dueQuestions(questions: questions, states: states, now: now)
          .length;

  static List<Map<String, dynamic>> recentScores(
      List<Map<String, dynamic>> history) {
    final valid = history
        .where((h) => date(h['completedAt']) != null && h['percent'] is num)
        .toList();
    valid.sort(
        (a, b) => date(b['completedAt'])!.compareTo(date(a['completedAt'])!));
    return valid.take(12).toList();
  }

  static Map<String, int> subjectPerformance(
      List<Map<String, dynamic>> history) {
    final total = <String, int>{};
    final correct = <String, int>{};
    for (final entry in history) {
      final subjects = entry['bySubject'];
      if (subjects is! Map) continue;
      for (final item in subjects.entries) {
        if (item.value is! Map) continue;
        final counts = item.value as Map;
        final t = counts['total'];
        final c = counts['correct'];
        if (t is! num || c is! num || t <= 0 || c < 0 || c > t) continue;
        final name = item.key.toString();
        total[name] = (total[name] ?? 0) + t.toInt();
        correct[name] = (correct[name] ?? 0) + c.toInt();
      }
    }
    return {
      for (final name in total.keys)
        name: (100 * correct[name]! / total[name]!).round()
    };
  }

  static List<String> alerts(
      {required List<Map<String, dynamic>> questions,
      required List<Map<String, dynamic>> states,
      required List<Map<String, dynamic>> tasks,
      required List<Map<String, dynamic>> goals,
      required DateTime now,
      bool reviewsEnabled = true,
      bool deadlinesEnabled = true}) {
    final result = <String>[];
    if (reviewsEnabled) {
      final count = dueCount(questions, states, now);
      if (count > 0) result.add('لديك $count سؤالاً مستحقاً للمراجعة.');
    }
    if (deadlinesEnabled) {
      final today = DateTime(now.year, now.month, now.day);
      for (final group in [tasks, goals]) {
        for (final record in group) {
          if (record['done'] == true) continue;
          final deadline = date(record['field3']);
          if (deadline == null) continue;
          final day = DateTime(deadline.year, deadline.month, deadline.day);
          if (!day.isAfter(today)) {
            final title = record['field0']?.toString().trim() ?? '';
            result.add(
                'موعد مستحق: ${title.isEmpty ? 'عنصر بلا عنوان' : title} (${day.toIso8601String().substring(0, 10)}).');
          }
        }
      }
    }
    return result.take(30).toList();
  }
}
