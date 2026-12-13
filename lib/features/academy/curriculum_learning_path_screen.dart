import '../../app/design_tokens.dart';
import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/academy/academy_duration.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/curriculum_learning_path.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/assessments/objective_quiz.dart';
import '../assessments/objective_quiz_screen.dart';
import '../../core/storage/local_store.dart';
import 'lesson_reading_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// A functional study route through published lessons and their prerequisites.
/// It reads committed progress instead of displaying sample course cards.
class CurriculumLearningPathScreen extends StatefulWidget {
  const CurriculumLearningPathScreen({super.key, required this.store});
  final LocalStore store;

  @override
  State<CurriculumLearningPathScreen> createState() =>
      _CurriculumLearningPathScreenState();
}

class _CurriculumLearningPathScreenState
    extends State<CurriculumLearningPathScreen> {
  String search = '';
  String statusFilter = 'all';

  static const labels = <String, String>{
    'all': 'كل الدروس',
    CurriculumLearningPath.ready: 'جاهزة للدراسة',
    CurriculumLearningPath.active: 'قيد الدراسة',
    CurriculumLearningPath.blocked: 'تحتاج متطلبات',
    CurriculumLearningPath.studied: 'دُرست سابقاً',
  };

  static IconData symbol(String status) {
    switch (status) {
      case CurriculumLearningPath.ready:
        return Icons.play_circle_outline;
      case CurriculumLearningPath.active:
        return Icons.auto_stories_outlined;
      case CurriculumLearningPath.blocked:
        return Icons.lock_outline;
      default:
        return Icons.check_circle_outline;
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AcademyAppBar(
          title: const Text('مساري التعليمي'),
          bottom: const HorizonAppBarAccent()),
      body: ValueListenableBuilder<int>(
        valueListenable: widget.store.revision,
        builder: (context, _, __) {
          try {
            final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
            final links = widget.store.readRecords(AcademyCurriculum.linksKey);
            final progress = widget.store.readRecords(LessonProgress.key);
            final questions =
                widget.store.readRecords(ObjectiveQuiz.questionsKey);
            final attempts =
                widget.store.readRecords(ObjectiveQuiz.attemptsKey);
            final byId = {for (final n in nodes) n['id'].toString(): n};
            final all = CurriculumLearningPath.build(
                nodes: nodes,
                links: links,
                progress: progress,
                questions: questions,
                attempts: attempts);
            final query = search.trim().toLowerCase();
            final items = all
                .where((lesson) =>
                    (statusFilter == 'all' || lesson.status == statusFilter) &&
                    (query.isEmpty ||
                        lesson.title.toLowerCase().contains(query)))
                .toList();
            final readyCount = all
                .where((n) => n.status == CurriculumLearningPath.ready)
                .length;
            final studiedCount = all
                .where((n) => n.status == CurriculumLearningPath.studied)
                .length;
            final blockedCount = all
                .where((n) => n.status == CurriculumLearningPath.blocked)
                .length;
            return HorizonListView
                .children(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: AcademyDesignMetrics.scaled(context, 25),
                  gradient: LinearGradient(
                      // White text below: each stop darkened to 5:1 at least.
                      colors: DesignTokens.fitUnder(Colors.white, [
                    theme.colorScheme.primary,
                    theme.colorScheme.tertiary,
                  ])),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.route_outlined,
                          color: Colors.white, size: 34),
                      const SizedBox(height: 8),
                      const Text('خطوتك القادمة مبنية على متطلباتك',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      const Text(
                          'تظهر الدروس المنشورة فقط. يعتمد الترتيب على سجلات دراستك الحقيقية، '
                          'ولا يحوّل مشاهدة الدرس إلى شهادة إتقان.',
                          style: TextStyle(color: Colors.white)),
                    ]),
              ),
              const SizedBox(height: 12),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                HorizonInfoChip(
                    avatar: const Icon(Icons.menu_book_outlined, size: 18),
                    label: Text('المتاح: ${all.length}')),
                HorizonInfoChip(
                    avatar: const Icon(Icons.play_circle_outline, size: 18),
                    label: Text('جاهز: $readyCount')),
                HorizonInfoChip(
                    avatar: const Icon(Icons.check_circle_outline, size: 18),
                    label: Text('درست: $studiedCount')),
                HorizonInfoChip(
                    avatar: const Icon(Icons.lock_outline, size: 18),
                    label: Text('يحتاج متطلبات: $blockedCount')),
              ]),
              const SizedBox(height: 14),
              TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                decoration: const InputDecoration(
                    labelText: 'ابحث عن درس منشور',
                    prefixIcon: Icon(Icons.search_outlined),
                    border: OutlineInputBorder()),
                onChanged: (v) => setState(() => search = v),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final choice in labels.entries)
                  ChoiceChip(
                      label: Text(choice.value),
                      selected: statusFilter == choice.key,
                      onSelected: (_) =>
                          setState(() => statusFilter = choice.key)),
              ]),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) =>
                            ObjectiveQuizScreen(store: widget.store))),
                icon: const Icon(Icons.quiz_outlined),
                label: const Text('اختبار المهارات والمتطلبات محلياً'),
              ),
              const SizedBox(height: 8),
              if (items.isEmpty)
                const HorizonListRow(
                    leading: Icon(Icons.info_outline),
                    title: Text('لا توجد دروس مطابقة'),
                    subtitle: Text(
                        'جرّب تغيير المرشح أو اطلب نشر دروس جديدة من إدارة الأكاديمية.')),
              for (final item in items)
                HorizonPanel(
                    padding: EdgeInsets.zero,
                    child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              HorizonListRow(
                                  leading: CircleAvatar(
                                      child: Icon(symbol(item.status))),
                                  title: Text(item.title,
                                      style: theme.textTheme.titleMedium),
                                  subtitle: Text(
                                      '${labels[item.status]} • ${AcademyDuration.format(item.durationSeconds)} مخططة'),
                                  trailing: const Icon(Icons.chevron_left),
                                  onTap: item.status ==
                                          CurriculumLearningPath.blocked
                                      ? null
                                      : () => _openLesson(item.id)),
                              if (item.missingNames.isNotEmpty)
                                Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                        start: 14, end: 14, bottom: 8),
                                    child: Text(
                                        'المتطلبات غير المستوفاة: ${item.missingNames.join('، ')}',
                                        style: theme.textTheme.bodySmall)),
                              for (final requiredId in item.missingIds)
                                if (byId[requiredId]?['type'] == 'skill')
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12),
                                      child: OutlinedButton.icon(
                                        onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    ObjectiveQuizScreen(
                                                        store: widget.store,
                                                        initialSkillId:
                                                            requiredId))),
                                        icon: const Icon(Icons.quiz_outlined),
                                        label: Text(
                                            'تقييم مهارة: ${byId[requiredId]?['title'] ?? requiredId}'),
                                      )),
                              Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: TextButton.icon(
                                    onPressed: item.status ==
                                            CurriculumLearningPath.blocked
                                        ? null
                                        : () => _openLesson(item.id),
                                    icon:
                                        const Icon(Icons.open_in_new_outlined),
                                    label: const Text('فتح الدرس وملاحظاتي'),
                                  )),
                            ]))),
              const SizedBox(height: 30),
              Text(
                  'ملاحظة: متطلبات المهارات يمكن استيفاؤها بتقييم موضوعي محلي مرتبط '
                  'بإصدار المهارة والأسئلة. هذا إثبات تدريب على الجهاز، وليس اعتماداً أكاديمياً مؤسسياً.',
                  style: theme.textTheme.bodySmall),
              const SizedBox(height: 60),
            ]);
          } catch (e) {
            return Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: SelectableText(
                        'تعذر عرض مسار التعلم دون تغيير سجلاتك: ${describeError(e)}')));
          }
        },
      ),
    );
  }

  Future<void> _openLesson(String lessonId) async {
    await Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                LessonReadingScreen(store: widget.store, lessonId: lessonId)));
    // ValueListenableBuilder refreshes after a successful committed write.
  }
}
