import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/learning/assessment_insights.dart';
import '../../core/learning/assessment_trends.dart';
import '../../core/learning/lesson_review_recommendations.dart';
import '../../core/learning/lesson_review_plan.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/review_followup.dart';
import '../../core/learning/review_outcomes.dart';
import '../../core/learning/plan_calendar_bridge.dart';
import '../../core/learning/study_planner.dart';
import '../../core/learning/content_links.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/storage/local_store.dart';
import 'assessment_screen.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/storage/extended_backup_validation.dart';
import '../assessments/objective_quiz_screen.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/premium_stat_grid.dart';
import '../../app/widgets/reference_design_shell.dart';
import '../../app/widgets/reference_analytics.dart';

class AssessmentInsightsScreen extends StatefulWidget {
  const AssessmentInsightsScreen(
      {super.key, required this.store, this.selectedAttemptId});

  /// Exact self-assessment record selected from the activity journal.
  final String? selectedAttemptId;
  final LocalStore store;
  @override
  State<AssessmentInsightsScreen> createState() =>
      _AssessmentInsightsScreenState();
}

class _AssessmentInsightsScreenState extends State<AssessmentInsightsScreen> {
  List<Map<String, dynamic>>? history;
  List<Map<String, dynamic>> objectiveAttempts = [];
  String? objectiveError;
  String? error;
  List<Map<String, dynamic>> recommendations = [];
  void refresh() {
    try {
      final records = widget.store.readRecords(AssessmentEngine.historyKey);
      try {
        final objective = widget.store.readRecords(ObjectiveQuiz.attemptsKey);
        ExtendedBackupValidation.validate(ObjectiveQuiz.attemptsKey, objective);
        objectiveAttempts = objective;
        objectiveError = null;
      } catch (_) {
        objectiveAttempts = [];
        objectiveError =
            'تعذر قراءة سجل الاختبارات الموضوعية؛ لم تُعدّل البيانات.';
      }
      final links = widget.store.readRecords(ContentLinks.key);
      final nodes = widget.store.readRecords(LearningGraph.key);
      final hints = LessonReviewRecommendations.fromHistory(
          history: records, links: links, nodes: nodes);
      setState(() {
        history = records;
        recommendations = hints;
        error = null;
      });
    } catch (_) {
      setState(() {
        history = null;
        error = 'تعذرت قراءة سجل التقييم؛ لم تُعدّل البيانات المحفوظة.';
      });
    }
  }

  Future<void> createReviewPlan() async {
    try {
      final existing = widget.store.readRecords(StudyPlan.key);
      final draft = LessonReviewPlan.merge(
          existing: existing,
          recommendations: recommendations,
          start: DateTime.now());
      final added = draft.length - existing.length;
      if (added == 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('لا توجد دروس جديدة لإضافتها إلى الخطة.')));
        }
        return;
      }
      if (!mounted) return;
      final approved = await horizonShowDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                title: const Text('إنشاء خطة مراجعة'),
                content: Text(
                    'إضافة $added مهام مراجعة خلال 7 أيام (30 دقيقة للمهمة) دون حذف المهام الحالية؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('إضافة')),
                ],
              ));
      if (approved != true) return;
      // Re-read before saving so changes made while the dialog was open survive.
      final latest = widget.store.readRecords(StudyPlan.key);
      final updated = LessonReviewPlan.merge(
          existing: latest,
          recommendations: recommendations,
          start: DateTime.now());
      await widget.store.writeRecords(StudyPlan.key, updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'أضيفت ${updated.length - latest.length} مهام مراجعة إلى الخطة.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تعذر إنشاء خطة المراجعة؛ لم تتغير البيانات.')));
      }
    }
  }

  Future<void> addReviewSessions() async {
    try {
      final plan = widget.store.readRecords(StudyPlan.key);
      final review = ReviewFollowup.reviewTasks(plan);
      final existing = widget.store.readRecords(StudyPlanner.sessionsKey);
      final merged = PlanCalendarBridge.merge(existing, review);
      final added = merged.length - existing.length;
      if (!mounted) return;
      if (added == 0) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('لا توجد جلسات مراجعة جديدة لإضافتها.')));
        return;
      }
      final approved = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('إضافة جلسات المراجعة'),
                content: Text(
                    'إضافة $added جلسة مراجعة إلى التقويم عند الخامسة مساءً؟ لن تُحذف الجلسات السابقة. افتح التقويم لاحقاً لتحديث إشعارات الهاتف.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إضافة')),
                ],
              ));
      if (approved != true) return;
      final latest = widget.store.readRecords(StudyPlanner.sessionsKey);
      final updated = PlanCalendarBridge.merge(latest,
          ReviewFollowup.reviewTasks(widget.store.readRecords(StudyPlan.key)));
      await widget.store.writeRecords(StudyPlanner.sessionsKey, updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'أضيفت ${updated.length - latest.length} جلسة مراجعة. افتح التقويم لتحديث الإشعارات.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('تعذر إضافة جلسات المراجعة؛ لم تتغير بيانات التقويم.')));
      }
    }
  }

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Widget _section(
          {required String title,
          required IconData icon,
          String? note,
          required List<Widget> children}) =>
      HorizonPanel(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          HorizonSectionHeader(title: title, icon: icon, subtitle: note),
          const SizedBox(height: 4),
          ...children,
        ]),
      );

  Widget _bar(double value) => ClipRRect(
      borderRadius: AcademyDesignMetrics.scaled(context, 8),
      child: LinearProgressIndicator(
          value: value.clamp(0, 1).toDouble(), minHeight: 9));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subjects = AssessmentInsights.bySubject(history ?? []);
    final points = AssessmentTrends.timeline(history ?? []);
    final change = AssessmentTrends.latestChange(points);
    final priorities = AssessmentTrends.reviewPriorities(subjects);
    final currentObjective =
        objectiveAttempts.isEmpty ? null : objectiveAttempts.first;
    final objectiveTotal = currentObjective?['total'] is int
        ? currentObjective!['total'] as int
        : 0;
    final objectiveCorrect = currentObjective?['correct'] is int
        ? currentObjective!['correct'] as int
        : 0;
    final chartPoints = points.reversed.take(6).toList().reversed.toList();
    final weakSubjects = subjects.take(5).toList();
    Map<String, int>? reviewStats;
    List<Map<String, dynamic>> outcomes = [];
    try {
      final plan = widget.store.readRecords(StudyPlan.key);
      reviewStats = ReviewFollowup.summary(plan);
      outcomes = ReviewOutcomes.compare(history: history ?? [], plan: plan);
    } catch (_) {
      // A damaged plan must not block the assessment history screen.
    }
    final objectiveSection = _section(
        icon: Icons.fact_check_outlined,
        title: 'الاختبارات الموضوعية',
        note: 'تصحيح آلي لأسئلة الاختيار من متعدد',
        children: [
          if (objectiveError != null)
            Text(objectiveError!,
                style: TextStyle(color: theme.colorScheme.error)),
          if (objectiveAttempts.isEmpty && objectiveError == null)
            const HorizonInlineEmpty('لا توجد محاولات موضوعية مصححة حتى الآن.'),
          if (objectiveAttempts.isNotEmpty) ...[
            Row(children: [
              Expanded(
                  child: HorizonStatTile(
                      label: 'عدد المحاولات',
                      value: '${objectiveAttempts.length}',
                      icon: Icons.format_list_numbered_rounded)),
              const SizedBox(width: 12),
              Expanded(
                  child: HorizonStatTile(
                      label: 'آخر نتيجة',
                      value: '${objectiveAttempts.first['percent']}٪',
                      hint:
                          '${objectiveAttempts.first['correct']} / ${objectiveAttempts.first['total']}',
                      icon: Icons.task_alt_rounded)),
            ]),
            const SizedBox(height: 8),
            Text(
                'النسبة تخص أسئلة الاختيار من متعدد المُصححة، ولا تُضاف إلى مؤشر التذكر الذاتي.',
                style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ObjectiveQuizScreen(store: widget.store)));
                if (mounted) refresh();
              },
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('فتح الاختبارات الموضوعية')),
        ]);

    return Scaffold(
      appBar: AcademyAppBar(
          title: const Text('تحليل التقييمات حسب المادة'),
          bottom: const HorizonAppBarAccent()),
      body: HorizonListView.children(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            if (widget.selectedAttemptId != null)
              Builder(builder: (context) {
                final matches = (history ?? [])
                    .where((r) => r['id'] == widget.selectedAttemptId)
                    .toList();
                if (matches.length != 1) {
                  return const HorizonNotice(
                      icon: Icons.link_off,
                      title: 'تعذر فتح المحاولة المحددة',
                      body:
                          'المحاولة غير موجودة أو معرفها مكرر. لم يتم اختيار محاولة أخرى.');
                }
                final attempt = matches.single;
                final percent = attempt['percent'];
                return Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('المحاولة المحددة من سجل النشاط',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold)),
                              const SizedBox(height: 8),
                              Text(
                                  'وقت الإكمال: ${attempt['completedAt'] ?? 'غير متاح'}'),
                              Text(
                                  'النتيجة الذاتية: ${percent is num ? '$percent٪' : 'غير متاحة'}'),
                              Text(
                                  'الإجابات المتذكّرة: ${attempt['correct'] ?? '—'} من ${attempt['total'] ?? '—'}'),
                              const Text(
                                  'هذه نتيجة تقييم ذاتي وليست إثباتًا مستقلًا للإتقان.'),
                            ])));
              }),
            ReferenceHeroDeck(
              title: 'تحليل التقييمات',
              subtitle:
                  'النتائج تفصل بين التذكر الذاتي والتصحيح الآلي، مع مخطط بصري أوضح وأزرار إجراءات سريعة على نمط اللوحات المرجعية.',
              icon: Icons.insights_rounded,
              metrics: [
                PremiumStat(
                    label: 'التقييمات',
                    count: history?.length ?? 0,
                    icon: Icons.history_edu_outlined),
                PremiumStat(
                    label: 'اختبارات موضوعية',
                    count: objectiveAttempts.length,
                    icon: Icons.fact_check_outlined),
                PremiumStat(
                    label: 'توصيات مراجعة',
                    count: recommendations.length,
                    icon: Icons.auto_awesome_motion_outlined),
                PremiumStat(
                    label: 'متابعة المراجعة',
                    count: reviewStats?['pending'] ?? 0,
                    icon: Icons.pending_actions_outlined),
              ],
              actions: [
                ReferenceQuickAction(
                    label: 'بدء تقييم جديد',
                    icon: Icons.quiz_outlined,
                    onTap: () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  AssessmentScreen(store: widget.store)));
                      if (mounted) refresh();
                    },
                    selected: true),
                ReferenceQuickAction(
                    label: 'إنشاء خطة مراجعة',
                    icon: Icons.playlist_add_check_circle_outlined,
                    onTap: recommendations.isEmpty ? null : createReviewPlan),
                ReferenceQuickAction(
                    label: 'إضافة جلسات للتقويم',
                    icon: Icons.event_available_outlined,
                    onTap: (reviewStats == null || recommendations.isEmpty)
                        ? null
                        : addReviewSessions),
              ],
            ),
            const SizedBox(height: 14),
            ReferenceAnalyticsGrid(children: [
              ReferenceDonutChart(
                  title: 'آخر اختبار موضوعي',
                  subtitle: 'تصحيح آلي مُسجّل؛ لا يخلط بالتذكر الذاتي.',
                  metrics: [
                    ReferenceMetric('إجابات صحيحة', objectiveCorrect),
                    ReferenceMetric(
                        'إجابات خاطئة', objectiveTotal - objectiveCorrect),
                  ],
                  onSelect: objectiveTotal == 0
                      ? null
                      : (_) async {
                          await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                  builder: (_) => ObjectiveQuizScreen(
                                      store: widget.store)));
                          if (mounted) refresh();
                        }),
              ReferenceTrendChart(
                  title: 'تطور التذكر الذاتي',
                  subtitle: 'آخر ستة تقييمات مؤرخة من سجل التذكر فقط.',
                  points: [
                    for (final point in chartPoints)
                      ReferenceTrendPoint(
                          (point['date'] as DateTime)
                              .toIso8601String()
                              .substring(5, 10),
                          (point['percent'] as int).toDouble(),
                          description:
                              '${(point['date'] as DateTime).toIso8601String().substring(0, 10)} • ${point['percent']}٪، من ${(point['recalled'] as int)} / ${(point['total'] as int)} إجابات ذاتية')
                  ],
                  onSelect: (index) {
                    final point = chartPoints[index];
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(
                            'تقييم ${point['date'].toString().substring(0, 10)}: ${point['percent']}٪ من سجلات التذكر الذاتي')));
                  }),
              ReferenceBarsChart(
                  title: 'مواد تحتاج مراجعة',
                  subtitle:
                      'نسبة التذكر الذاتي حسب المادة؛ اضغط لمراجعة اتجاه المادة.',
                  metrics: [
                    for (final subject in weakSubjects)
                      ReferenceMetric(subject['subject'] as String,
                          subject['percent'] as int)
                  ],
                  onSelect: (index) {
                    final subject = weakSubjects[index]['subject'] as String;
                    final samples = AssessmentTrends.timeline(history ?? [],
                        subject: subject);
                    final latest = samples.isEmpty
                        ? 'لا توجد عينات مؤرخة'
                        : '${samples.last['percent']}٪ في ${samples.last['date'].toString().substring(0, 10)}';
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(
                            '$subject: $latest • ${samples.length} تقييمًا')));
                  }),
            ]),
            const SizedBox(height: 14),
            objectiveSection,
            const SizedBox(height: 12),
            FilledButton.icon(
                onPressed: () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              AssessmentScreen(store: widget.store)));
                  if (mounted) refresh();
                },
                icon: const Icon(Icons.quiz_outlined),
                label: const Text('بدء تقييم جديد')),
            const SizedBox(height: 12),
            if (points.isNotEmpty)
              _section(
                  icon: Icons.show_chart_rounded,
                  title: 'تطور التذكر الذاتي',
                  children: [
                    Text(
                        'آخر تقييم: ${points.last['percent']}٪ • عدد التقييمات المؤرخة: ${points.length}'),
                    if (change != null)
                      Text(
                          'التغير عن التقييم السابق: ${change > 0 ? '+' : ''}$change نقطة مئوية'),
                    const SizedBox(height: 10),
                    for (final point in points.reversed.take(5))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          SizedBox(
                              width: 100,
                              child: Text(
                                  (point['date'] as DateTime)
                                      .toIso8601String()
                                      .substring(0, 10),
                                  style: theme.textTheme.bodySmall)),
                          Expanded(
                              child: _bar((point['percent'] as int) / 100)),
                          const SizedBox(width: 8),
                          Text('${point['percent']}٪'),
                        ]),
                      ),
                  ]),
            if (reviewStats != null && reviewStats['total']! > 0) ...[
              const SizedBox(height: 12),
              _section(
                  icon: Icons.event_repeat_outlined,
                  title: 'متابعة خطة المراجعة',
                  children: [
                    Text(
                        'مكتمل: ${reviewStats['completed']} من ${reviewStats['total']} • متأخر: ${reviewStats['overdue']}'),
                    const SizedBox(height: 8),
                    _bar(reviewStats['completionPercent']! / 100),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                        onPressed: addReviewSessions,
                        icon: const Icon(Icons.event_available_outlined),
                        label: const Text('إضافة جلسات المراجعة إلى التقويم')),
                    const SizedBox(height: 6),
                    Text(
                        'إكمال المهمة لا يثبت تحسن التذكر؛ أجرِ تقييماً جديداً للمقارنة.',
                        style: theme.textTheme.bodySmall),
                  ]),
            ],
            if (outcomes.isNotEmpty) ...[
              const SizedBox(height: 12),
              _section(
                  icon: Icons.compare_arrows_rounded,
                  title: 'مقارنة التذكر حول موعد المراجعة',
                  note:
                      'مقارنة وصفية للتقييم العام حول تاريخ تسجيل الإنجاز إن توفر، وإلا حول الموعد المجدول. تاريخ التسجيل لا يثبت وقت الدراسة الفعلي أو سبب التحسن.',
                  children: [
                    for (final item in outcomes.take(10))
                      HorizonListRow(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item['title'] as String),
                          subtitle: Text(
                              'قبل: ${item['beforePercent']}٪ • بعد: ${item['afterPercent']}٪ • ${item['comparisonBasis'] == 'recorded' ? 'تاريخ تسجيل الإنجاز' : 'الموعد المجدول'}'),
                          trailing: Text(
                              '${(item['changePoints'] as int) > 0 ? '+' : ''}${item['changePoints']} نقطة',
                              style: theme.textTheme.labelLarge
                                  ?.copyWith(fontWeight: FontWeight.w800))),
                  ]),
            ],
            if (recommendations.isNotEmpty) ...[
              const SizedBox(height: 12),
              _section(
                  icon: Icons.menu_book_outlined,
                  title: 'دروس مرتبطة بأسئلة تحتاج مراجعة',
                  note:
                      'تظهر فقط عند ربط سؤال بعنصر تعليمي صراحةً. الأعداد مبنية على التقييم الذاتي وقد تتكرر عبر المحاولات.',
                  children: [
                    FilledButton.icon(
                        onPressed: createReviewPlan,
                        icon: const Icon(Icons.event_note_outlined),
                        label:
                            const Text('إضافة الدروس إلى خطة مراجعة أسبوعية')),
                    const SizedBox(height: 6),
                    for (final item in recommendations.take(15))
                      HorizonListRow(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.menu_book_outlined),
                          title: Text(item['title'] as String),
                          subtitle:
                              Text('مرات تعثر التذكر: ${item['missedCount']}')),
                  ]),
            ],
            if (priorities.isNotEmpty) ...[
              const SizedBox(height: 12),
              _section(
                  icon: Icons.flag_outlined,
                  title: 'مواد مقترحة للمراجعة',
                  note:
                      'اقتراح مبني على تذكر ذاتي أقل من 70٪؛ لا يحدد دروساً بعينها.',
                  children: [Text(priorities.join(' • '))]),
            ],
            if (error != null) ...[
              const SizedBox(height: 12),
              HorizonPanel(
                  child: Text(error!,
                      style: TextStyle(color: theme.colorScheme.error))),
            ],
            if (history != null && subjects.isEmpty) ...[
              const SizedBox(height: 12),
              const HorizonEmptyState(
                  icon: Icons.bar_chart_rounded,
                  title: 'لا توجد نتائج صالحة بعد',
                  body: 'أكمل تقييماً من بنك الأسئلة لتظهر التحليلات.'),
            ],
            for (final item in subjects)
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _section(
                      icon: Icons.school_outlined,
                      title: item['subject'] as String,
                      children: [
                        _bar((item['percent'] as int) / 100),
                        const SizedBox(height: 8),
                        Text(
                            'تذكر ذاتي: ${item['percent']}٪ • ${item['recalled']} من ${item['questions']} إجابة • ${item['attempts']} تقييمات',
                            style: theme.textTheme.bodySmall),
                      ])),
          ]),
    );
  }
}
