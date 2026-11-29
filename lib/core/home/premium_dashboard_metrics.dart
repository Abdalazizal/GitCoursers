import '../learning/home_overview.dart';
import '../learning/dashboard_activity.dart';

/// Display-only aggregation from actual persisted study, progress and
/// assessment records. It never changes scores or grants mastery.
class PremiumDashboardMetrics {
  const PremiumDashboardMetrics(
      {required this.lessons,
      required this.lessonsDone,
      required this.tasks,
      required this.tasksDone,
      required this.overdue,
      required this.assessments,
      required this.weeklyCompletions});

  final int lessons;
  final int lessonsDone;
  final int tasks;
  final int tasksDone;
  final int overdue;
  final int assessments;
  final List<int> weeklyCompletions;

  /// Null means there is no denominator: the UI must show "لا توجد بيانات"
  /// instead of an invented 0% or a made-up percentage.
  double? get tasksProgress =>
      tasks == 0 ? null : (tasksDone / tasks).clamp(0.0, 1.0).toDouble();
  double? get lessonProgress =>
      lessons == 0 ? null : (lessonsDone / lessons).clamp(0.0, 1.0).toDouble();
  int get weeklyTotal => weeklyCompletions.fold<int>(0, (a, b) => a + b);

  factory PremiumDashboardMetrics.fromRecords({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> assessments,
    DateTime? now,
  }) {
    final stats = HomeOverview.summary(
        nodes: nodes,
        progress: progress,
        plan: plan,
        assessments: assessments,
        now: now);
    int count(String name) => stats[name] ?? 0;
    return PremiumDashboardMetrics(
        lessons: count('lessons'),
        lessonsDone: count('lessonsDone'),
        tasks: count('tasks'),
        tasksDone: count('tasksDone'),
        overdue: count('overdue'),
        assessments: count('assessments'),
        weeklyCompletions: List<int>.unmodifiable(
            DashboardActivity.completionsThisWeek(plan, now: now)));
  }
}
