import '../learning/study_plan.dart';
import '../learning/study_planner.dart';
import '../learning/assessment_insights.dart';

/// Explainable, local-only suggestions based on persisted learning records.
/// No AI service, background scheduling, or data mutation is performed here.
class StudentDashboardRecommendations {
  static List<Map<String, String>> build({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> goals,
    required List<Map<String, dynamic>> journeys,
    required List<Map<String, dynamic>> sessions,
    required Map<String, int> integrity,
    List<Map<String, dynamic>> progress = const [],
    List<Map<String, dynamic>> assessments = const [],
    required DateTime now,
    int limit = 5,
  }) {
    if (limit < 1) return const [];
    final today = DateTime(now.year, now.month, now.day);
    final overdue = tasks
        .where((t) =>
            t['done'] != true &&
            (StudyPlan.parseDateOnly(t['date'])?.isBefore(today) ?? false))
        .length;
    final due = tasks
        .where((t) =>
            t['done'] != true && StudyPlan.parseDateOnly(t['date']) == today)
        .length;
    final pendingSessions = sessions
        .where((s) =>
            StudyPlanner.validSession(s) &&
            s['done'] != true &&
            s['cancelled'] != true &&
            !StudyPlanner.parseTime(s['startsAt'])!.isBefore(now) &&
            StudyPlanner.parseTime(s['startsAt'])!
                .isBefore(now.add(const Duration(days: 1))))
        .length;
    final unfinishedJourneys = journeys.where((j) {
      final steps = j['steps'];
      return steps is List &&
          steps.any((step) => step is Map && step['done'] == false);
    }).length;
    final activeGoals = goals.where((g) => g['archived'] != true).length;
    final issues = (integrity['brokenLinks'] ?? 0) +
        (integrity['invalidGoals'] ?? 0) +
        (integrity['invalidJourneys'] ?? 0) +
        (integrity['invalidSessions'] ?? 0) +
        (integrity['invalidFocus'] ?? 0);
    final suggestions = <Map<String, String>>[];
    void add(String title, String reason, String action) => suggestions.add({
          'title': title,
          'reason': reason,
          'action': action,
        });
    if (issues > 0) {
      add(
          'مراجعة سلامة بيانات الدراسة',
          'اكتُشفت $issues مشكلة محتملة؛ راجع السجلات قبل الاعتماد على المؤشرات.',
          'refresh');
    }
    if (overdue > 0) {
      add('معالجة المهام المتأخرة', 'لديك $overdue مهمة متأخرة غير منجزة.',
          'urgent');
    }
    if (due > 0) {
      add('ابدأ بمهام اليوم', 'توجد $due مهمة مستحقة اليوم.', 'tasks');
    }
    if (pendingSessions > 0) {
      add(
          'الاستعداد للجلسات القادمة',
          'لديك $pendingSessions جلسة خلال الأربع والعشرين ساعة القادمة.',
          'focus');
    }
    if (unfinishedJourneys > 0) {
      add('استكمال الرحلات الدراسية',
          'توجد $unfinishedJourneys رحلة بها خطوات غير مكتملة.', 'plan');
    }
    // Assessment results are self-reported practice signals, not certified mastery.
    final weak = AssessmentInsights.bySubject(assessments)
        .where((row) =>
            (row['questions'] as int) >= 3 && (row['percent'] as int) < 60)
        .toList();
    if (weak.isNotEmpty) {
      final subject = weak.first['subject'];
      final percent = weak.first['percent'];
      add(
          'مراجعة مادة تحتاج تدريبًا',
          'نتيجة التدريب المسجلة في $subject هي $percent٪؛ راجع الأخطاء وأعد التدريب.',
          'assessments');
    }
    final unfinishedLessons =
        progress.where((row) => row['status'] == 1).length;
    if (unfinishedLessons > 0) {
      add('استكمال الدروس المفتوحة',
          'هناك $unfinishedLessons درسًا مسجلًا قيد الدراسة.', 'progress');
    }
    if (activeGoals == 0) {
      add('تحديد هدف تعليمي', 'لا توجد أهداف نشطة في السجلات المحلية.', 'plan');
    }
    if (suggestions.isEmpty) {
      add(
          'خطط لخطوتك التعليمية التالية',
          'لا توجد استحقاقات أو تنبيهات من البيانات المتاحة حاليًا.',
          'new_task');
    }
    return suggestions.take(limit).toList(growable: false);
  }
}
