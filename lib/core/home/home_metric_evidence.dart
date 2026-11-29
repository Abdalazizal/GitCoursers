import '../learning/assessment_engine.dart';
import '../learning/learning_graph.dart';
import '../learning/lesson_progress.dart';
import '../learning/study_plan.dart';
import 'home_focus.dart';
import 'home_hub.dart';

/// A metric is a local, derived view of source records, never an independent
/// claim of mastery or an editable counter. The source collection is explicit.
class HomeMetricEvidence {
  const HomeMetricEvidence(
      {required this.id,
      required this.title,
      required this.value,
      required this.sourceKey,
      required this.formula,
      required this.description,
      this.denominator,
      this.unavailable = false});
  final String id;
  final String title;
  final int value;
  final int? denominator;
  final String sourceKey;
  final String formula;
  final String description;
  final bool unavailable;

  int? get percentage => unavailable || denominator == null || denominator == 0
      ? null
      : (value * 100 / denominator!).round().clamp(0, 100).toInt();

  /// On missing/corrupt data the metric is never silently reported as zero.
  String get display => unavailable
      ? 'غير متاح'
      : denominator == null
          ? '$value'
          : '$value / $denominator';

  static List<HomeMetricEvidence> fromRecords({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> assessments,
    required List<Map<String, dynamic>> focusHistory,
    Set<String> unreadable = const <String>{},
    required DateTime now,
  }) {
    final nodeIds = nodes.map((e) => e['id']?.toString()).toSet();
    final finished = progress
        .where((e) => e['status'] == 2 && nodeIds.contains(e['id']?.toString()))
        .map((e) => e['id']?.toString())
        .toSet();
    final tasksDone = tasks.where((e) => e['done'] == true).length;
    final overdue = HomeHub.urgent(tasks, now).length;
    final focusSeconds = HomeFocus.weeklySeconds(focusHistory, now);
    final minutes = focusSeconds.fold<int>(0, (a, b) => a + b) ~/ 60;
    final invalidLessons = unreadable.contains(LearningGraph.key) ||
        unreadable.contains(LessonProgress.key);
    final invalidTasks = unreadable.contains(StudyPlan.key);
    return [
      HomeMetricEvidence(
          id: 'lessons',
          title: 'العناصر التعليمية المكتملة',
          value: finished.length,
          denominator: nodes.length,
          unavailable: invalidLessons,
          sourceKey: '${LearningGraph.key} + ${LessonProgress.key}',
          formula:
              'المعرّفات المكتملة الموجودة داخل خريطة التعلم ÷ جميع عناصر الخريطة',
          description: 'حالة إكمال مسجلة، وليست إثباتاً آلياً لإتقان مهارة.'),
      HomeMetricEvidence(
          id: 'tasks',
          title: 'إنجاز المهام',
          value: tasksDone,
          denominator: tasks.length,
          unavailable: invalidTasks,
          sourceKey: StudyPlan.key,
          formula: 'المهام التي حالتها done=true ÷ جميع مهام الخطة',
          description:
              'يُحسب من سجل الخطة الفعلي، ولا يُستنتج من الوقت المخطط.'),
      HomeMetricEvidence(
          id: 'overdue',
          title: 'مهام تجاوزت موعدها',
          value: overdue,
          unavailable: invalidTasks,
          sourceKey: StudyPlan.key,
          formula: 'المهام غير المنجزة ذات تاريخ صحيح أقدم من يوم الجهاز',
          description:
              'يعتمد على تاريخ اليوم المحلي؛ لا تُحسب السجلات ذات التاريخ غير الصحيح.'),
      HomeMetricEvidence(
          id: 'self_assessments',
          title: 'محاولات التقييم الذاتي',
          value: assessments.length,
          unavailable: unreadable.contains(AssessmentEngine.historyKey),
          sourceKey: AssessmentEngine.historyKey,
          formula: 'عدد سجلات تقييم التذكر الذاتي المحفوظة',
          description: 'تقدير ذاتي فقط، لا يمثل درجات اختبار مصحح موضوعياً.'),
      HomeMetricEvidence(
          id: 'focus_minutes',
          title: 'دقائق مؤقت التركيز هذا الأسبوع',
          value: minutes,
          unavailable: unreadable.contains(HomeFocus.historyKey),
          sourceKey: HomeFocus.historyKey,
          formula:
              'مجموع ثواني المؤقت المحفوظة في الأسبوع الحالي ÷ 60 (تقريب لأسفل)',
          description:
              'وقت سجله المؤقت؛ لا يمثل بالضرورة الوقت الذي تعلمت فيه فعلياً.'),
    ];
  }
}
