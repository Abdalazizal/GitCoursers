import 'progress_dashboard.dart';
import 'recurring_sessions.dart';
import 'spaced_review.dart';

/// Read-only synthesis of existing local study records. No automated grading.
class UnifiedProgress {
  static Map<String, dynamic> summarize({
    required List<Map<String, dynamic>> sessions,
    required List<Map<String, dynamic>> history,
    required List<Map<String, dynamic>> questions,
    required List<Map<String, dynamic>> reviewStates,
    required List<Map<String, dynamic>> goals,
    required DateTime now,
    List<Map<String, dynamic>> lessonProgress = const [],
  }) {
    final start = DateTime(now.year, now.month, now.day - 6);
    final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final calendar = RecurringSessions.progress(sessions, start, end);
    final recent = ProgressDashboard.recentScores(history);
    final scores = recent
        .where((e) => e['percent'] is num)
        .map((e) => (e['percent'] as num).toDouble())
        .toList();
    final average =
        scores.isEmpty ? null : scores.reduce((a, b) => a + b) / scores.length;
    final due = SpacedReview.dueQuestions(
            questions: questions, states: reviewStates, now: now)
        .length;
    final pendingGoals = goals.where((g) => g['done'] != true).length;
    final performance = ProgressDashboard.subjectPerformance(history);
    final weakSubjects = performance.entries
        .where((e) => e.value < 60)
        .map((e) => e.key)
        .toList()
      ..sort();
    return {
      'lessons': lessonCounts(lessonProgress),
      'calendar': calendar,
      'averageScore': average,
      'recentScores': recent,
      'dueReviews': due,
      'pendingGoals': pendingGoals,
      'weakSubjects': weakSubjects,
      'subjectPerformance': performance,
      'recommendations': [
        if (due > 0) 'راجع $due سؤالاً مستحقاً في المراجعة المتباعدة.',
        if (weakSubjects.isNotEmpty)
          'ركز على المواد الأقل من 60%: ${weakSubjects.join('، ')}.',
        if (pendingGoals > 0) 'راجع أهدافك المفتوحة ($pendingGoals).',
        if ((calendar['scheduled'] ?? 0) > 0 &&
            (calendar['completed'] ?? 0) == 0)
          'ابدأ بإكمال جلسة دراسية من جدول هذا الأسبوع.',
      ],
    };
  }

  /// Counts lesson statuses from LessonProgress records. Codes: 0 not started,
  /// 1 in study, 2 completed. A completed status is recorded study state, not
  /// an automated mastery claim. Duplicate ids and invalid rows are counted as
  /// `invalid` and never added to the totals.
  static Map<String, int> lessonCounts(List<Map<String, dynamic>> records) {
    final seen = <String>{};
    var notStarted = 0, inProgress = 0, completed = 0, invalid = 0;
    for (final row in records) {
      final id = row['id'];
      final status = row['status'];
      if (id is! String ||
          id.isEmpty ||
          status is! int ||
          status < 0 ||
          status > 2 ||
          !seen.add(id)) {
        invalid++;
        continue;
      }
      if (status == 0) {
        notStarted++;
      } else if (status == 1) {
        inProgress++;
      } else {
        completed++;
      }
    }
    return {
      'notStarted': notStarted,
      'inProgress': inProgress,
      'completed': completed,
      'invalid': invalid,
      'total': notStarted + inProgress + completed,
    };
  }
}
