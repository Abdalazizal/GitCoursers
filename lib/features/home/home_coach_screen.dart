import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/premium_stat_grid.dart';
import '../../app/widgets/reference_design_shell.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import '../../core/home/home_intelligence.dart';
import '../../core/home/home_decisions.dart';
import '../../core/home/home_goals.dart';
import '../../core/home/home_focus.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/learning/assessment_insights.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/learning/lesson_review_recommendations.dart';
import '../../core/learning/content_links.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/study_planner.dart';
import '../workspace/study_planner_screen.dart';
import '../../core/storage/local_store.dart';
import 'home_focus_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Local explanation-based learning planner. It never sends student data out.
class HomeCoachScreen extends StatefulWidget {
  const HomeCoachScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<HomeCoachScreen> createState() => _HomeCoachScreenState();
}

class _HomeCoachScreenState extends State<HomeCoachScreen> {
  final message = TextEditingController();
  int minutes = 60;
  final availableTime = TextEditingController(text: '60');
  int calendarStartDelay = 15;
  int calendarBreakMinutes = 5;
  List<Map<String, dynamic>> ranked = [];
  List<Map<String, dynamic>> suggested = [];
  String? error;
  String answer = '';
  String lastPrompt = '';
  bool saving = false;
  @override
  void initState() {
    super.initState();
    _evaluate();
  }

  @override
  void dispose() {
    message.dispose();
    availableTime.dispose();
    super.dispose();
  }

  void _evaluate() {
    try {
      final plan = widget.store.readRecords(StudyPlan.key);
      final nodes = widget.store.readRecords(LearningGraph.key);
      final progress = widget.store.readRecords(LessonProgress.key);
      final assessments = widget.store.readRecords(AssessmentEngine.historyKey);
      if (StudyPlan.validate(plan).isNotEmpty) {
        throw const FormatException('Plan invalid');
      }
      if (LessonProgress.validate(progress).isNotEmpty) {
        throw const FormatException('Progress invalid');
      }
      final rows = HomeDecisions.withGoals(
          ranked: HomeIntelligence.rank(
              tasks: plan,
              nodes: nodes,
              progress: progress,
              subjects: AssessmentInsights.bySubject(assessments),
              reviewLessons: LessonReviewRecommendations.fromHistory(
                  history: assessments,
                  links: widget.store.readRecords(ContentLinks.key),
                  nodes: nodes),
              now: DateTime.now()),
          goals: widget.store.readRecords(HomeGoals.key),
          tasks: plan,
          progress: progress,
          focus: widget.store.readRecords(HomeFocus.historyKey),
          assessments: assessments,
          now: DateTime.now());
      setState(() {
        ranked = rows;
        suggested =
            HomeIntelligence.sessionPlan(rows, availableMinutes: minutes);
        error = null;
      });
    } catch (_) {
      setState(() =>
          error = 'تعذر تحليل بعض بياناتك. لم يتم تعديل أو استبدال أي سجل.');
    }
  }

  void _send() {
    final text = message.text.trim();
    if (text.isNotEmpty) {
      minutes = HomeIntelligence.availableMinutes(text, fallback: minutes);
      availableTime.text = '$minutes';
    }
    _evaluate();
    setState(() {
      lastPrompt = text;
      answer = HomeIntelligence.explainQuestion(text, ranked);
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> _saveCalendar() async {
    if (saving || error != null || suggested.isEmpty) return;
    var startDelay = calendarStartDelay;
    var breaks = calendarBreakMinutes;
    final approvedOptions = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                  title: const Text('جدولة جلسات الدراسة'),
                  content: SizedBox(
                      width: 430,
                      child: SingleChildScrollView(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            const Text(
                                'يمكنك ضبط موعد البداية وفترة الاستراحة. لن تُعدّل الجلسات القديمة.'),
                            const SizedBox(height: 14),
                            Text('تبدأ بعد $startDelay دقيقة'),
                            Slider(
                                value: startDelay.toDouble(),
                                min: 0,
                                max: 120,
                                divisions: 24,
                                label: '$startDelay',
                                onChanged: (v) =>
                                    update(() => startDelay = v.round())),
                            const SizedBox(height: 8),
                            Text('استراحة بين الجلسات: $breaks دقيقة'),
                            Slider(
                                value: breaks.toDouble(),
                                min: 0,
                                max: 30,
                                divisions: 30,
                                label: '$breaks',
                                onChanged: (v) =>
                                    update(() => breaks = v.round())),
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('معاينة وإضافة')),
                  ],
                )));
    if (!mounted || approvedOptions != true) return;
    calendarStartDelay = startDelay;
    calendarBreakMinutes = breaks;
    final start = DateTime.now().add(Duration(minutes: startDelay));
    List<Map<String, dynamic>> old;
    List<Map<String, dynamic>> draft;
    try {
      old = widget.store.readRecords(StudyPlanner.sessionsKey);
      if (old.any((r) => !StudyPlanner.validSession(r))) {
        throw const FormatException(
            'Existing calendar contains invalid records');
      }
      draft = HomeIntelligence.calendarDraft(old, suggested, start,
          breakMinutes: breaks);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'تعذر إعداد الجلسات؛ بيانات التقويم بحاجة إلى مراجعة. لم نعدّلها.')));
      return;
    }
    final newItems = draft.length - old.length;
    if (newItems == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('كل هذه المهام لها جلسات مرتبطة بالفعل.')));
      return;
    }
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إضافة جلسات إلى التقويم'),
                content: Text(
                    'ستتم إضافة $newItems جلسات تبدأ بعد $startDelay دقيقة، مع $breaks دقائق راحة بينها.\nلا تُحذف جلساتك الحالية، ولا تتغير حالات المهام.\nهل تريد المتابعة؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إضافة الجلسات'))
                ]));
    if (confirmed != true) return;
    setState(() => saving = true);
    try {
      await widget.store.writeRecords(StudyPlanner.sessionsKey, draft);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'أُضيفت $newItems جلسات. افتح التقويم لتحديث إشعارات Android.')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر حفظ الجلسات: ${describeError(e)}')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalSuggestedMinutes = suggested.fold<int>(0,
        (sum, item) => sum + (((item['blockMinutes'] as num?)?.toInt()) ?? 0));
    int storedSessions = 0;
    try {
      storedSessions =
          widget.store.readRecords(StudyPlanner.sessionsKey).length;
    } catch (_) {}
    return Scaffold(
      appBar:
          AcademyAppBar(title: const Text('مساعد الدراسة المحلي'), actions: [
        IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'إعادة التحليل',
            onPressed: _evaluate),
      ]),
      body: HorizonListView
          .children(padding: const EdgeInsets.all(18), children: [
        DashboardVisualScope(
            store: widget.store,
            scope: 'assistant',
            title: 'تخصيص مؤشرات المساعد',
            builder: (context, options) => ReferenceHeroDeck(
                  title: 'مساعدك الذكي للمذاكرة',
                  subtitle:
                      'واجهة قرار محلية بتصميم أقرب إلى اللوحات المرجعية: تشرح الأولويات، وتقترح الجلسات، وتحافظ على خصوصية بياناتك.',
                  icon: Icons.auto_awesome_rounded,
                  compact: options.compact,
                  metrics: options.showCharts
                      ? [
                          PremiumStat(
                              label: 'الأولويات',
                              count: ranked.length,
                              icon: Icons.flag_outlined),
                          PremiumStat(
                              label: 'المقترح الآن',
                              count: suggested.length,
                              icon: Icons.bolt_outlined),
                          PremiumStat(
                              label: 'الدقائق المتاحة',
                              count: minutes,
                              icon: Icons.timer_outlined),
                          PremiumStat(
                              label: 'جلسات التقويم',
                              count: storedSessions,
                              icon: Icons.calendar_today_outlined),
                        ]
                      : const [],
                  actions: [
                    ReferenceQuickAction(
                        label: 'إعادة التحليل',
                        icon: Icons.refresh,
                        onTap: _evaluate,
                        selected: true),
                    ReferenceQuickAction(
                        label: 'إرسال السؤال',
                        icon: Icons.send_outlined,
                        onTap: _send),
                    ReferenceQuickAction(
                        label: 'فتح التقويم',
                        icon: Icons.calendar_month_outlined,
                        onTap: () async {
                          await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) =>
                                  StudyPlannerScreen(store: widget.store)));
                          if (mounted) _evaluate();
                        }),
                  ],
                )),
        const SizedBox(height: 12),
        ReferenceSplitLayout(
          primary:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ماذا ينبغي أن أدرس الآن؟',
                              style: Theme.of(context).textTheme.headlineSmall),
                          const SizedBox(height: 10),
                          const Text(
                              'أحلل مهامك المتأخرة والمستحقة والدروس النشطة والتذكر الذاتي، وأوضح سبب كل اقتراح.'),
                          const SizedBox(height: 12),
                          TextField(
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.short)
                              ],
                              controller: message,
                              decoration: InputDecoration(
                                  labelText: 'مثال: لدي 45 دقيقة، ماذا أدرس؟',
                                  suffixIcon: IconButton(
                                      tooltip: 'إرسال',
                                      onPressed: _send,
                                      icon: const Icon(Icons.send_outlined))),
                              onSubmitted: (_) => _send()),
                          const SizedBox(height: 10),
                          TextField(
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.short)
                              ],
                              controller: availableTime,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'الوقت المتاح بالدقائق (1–480)',
                                suffixIcon: IconButton(
                                    tooltip: 'تطبيق الوقت وإعادة حساب الخطة',
                                    icon:
                                        const Icon(Icons.check_circle_outline),
                                    onPressed: () {
                                      final next = int.tryParse(
                                          availableTime.text.trim());
                                      if (next == null ||
                                          next < 1 ||
                                          next > 480) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(const SnackBar(
                                                content: Text(
                                                    'أدخل عدد دقائق بين 1 و480')));
                                        return;
                                      }
                                      minutes = next;
                                      _evaluate();
                                    }),
                              ),
                              onSubmitted: (_) {
                                final next =
                                    int.tryParse(availableTime.text.trim());
                                if (next == null || next < 1 || next > 480) {
                                  return;
                                }
                                minutes = next;
                                _evaluate();
                              }),
                          const SizedBox(height: 10),
                          Wrap(spacing: 7, runSpacing: 7, children: [
                            for (final value in [
                              1,
                              5,
                              12,
                              20,
                              25,
                              45,
                              60,
                              90,
                              120
                            ])
                              ChoiceChip(
                                  label: Text('$value دقيقة'),
                                  selected: minutes == value,
                                  onSelected: (_) {
                                    minutes = value;
                                    availableTime.text = '$value';
                                    _evaluate();
                                  }),
                          ]),
                        ]))),
            if (error != null) ...[
              const SizedBox(height: 12),
              HorizonNotice(
                  icon: Icons.warning_amber, title: error!, isError: true),
            ],
            if (answer.isNotEmpty) ...[
              const SizedBox(height: 12),
              HorizonPanel(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    const HorizonSectionHeader(
                        title: 'المحادثة',
                        icon: Icons.forum_outlined,
                        subtitle:
                            'سؤالك وتفسير القواعد المحلية — دون اتصال بنموذج خارجي'),
                    if (lastPrompt.isNotEmpty)
                      ReferenceConversationBubble(text: lastPrompt),
                    ReferenceConversationBubble(
                        text: answer, isAssistant: true),
                  ])),
            ],
            const SizedBox(height: 12),
            Text('جدول مقترح — $minutes دقيقة متاحة',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (suggested.isEmpty)
              const HorizonEmptyState(
                  icon: Icons.inbox_outlined,
                  title:
                      'لا توجد أولويات واضحة بعد. أنشئ خطة أو ابدأ دراسة عنصر.')
            else
              for (var i = 0; i < suggested.length; i++)
                HorizonListRow(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(suggested[i]['title']?.toString() ?? 'عنصر'),
                  subtitle: Text(
                      '${suggested[i]['reason']}\nجلسة مقترحة: ${suggested[i]['blockMinutes']} دقيقة'),
                  isThreeLine: true,
                  trailing: const Icon(Icons.play_circle_outline),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => HomeFocusScreen(
                            store: widget.store,
                            suggestedTitle: suggested[i]['title']?.toString(),
                            suggestedTaskId: suggested[i]['type'] == 'task'
                                ? suggested[i]['id']?.toString()
                                : null)));
                    if (mounted) _evaluate();
                  },
                ),
            if (suggested.isNotEmpty) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                  onPressed: saving ? null : _saveCalendar,
                  icon: const Icon(Icons.event_available_outlined),
                  label: const Text('إضافة الجلسات المقترحة إلى التقويم')),
              TextButton.icon(
                  onPressed: () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) =>
                            StudyPlannerScreen(store: widget.store)));
                    if (mounted) _evaluate();
                  },
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: const Text('فتح التقويم وتحديث تنبيهاته')),
            ],
          ]),
          secondary:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  HorizonSectionHeader(
                      title: 'ملخص قرار اليوم',
                      icon: Icons.insights_rounded,
                      subtitle:
                          'بطاقات سريعة مستوحاة من الهوية المرجعية الداكنة'),
                  HorizonFlow(spacing: 8, runSpacing: 8, children: [
                    HorizonInfoChip(
                        label: Text('اقتراحات ${suggested.length}')),
                    HorizonInfoChip(
                        label: Text('الدقائق المقترحة $totalSuggestedMinutes')),
                    HorizonInfoChip(
                        label: Text('كل الأولويات ${ranked.length}')),
                  ]),
                  const SizedBox(height: 8),
                  const Text(
                      'كل عنصر في الجدول المقترح قابل للفتح، وتبقى القرارات تفسيرية فقط؛ لا تُطبَّق تغييرات على خطتك إلا عند الضغط صراحة على أزرار الحفظ.'),
                ])),
            const SizedBox(height: 12),
            if (ranked.isNotEmpty)
              HorizonPanel(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const HorizonSectionHeader(
                        title: 'أعلى الأولويات',
                        icon: Icons.trending_up_rounded,
                        subtitle:
                            'الخمسة الأولى بعد تطبيق قواعد الترتيب المحلية'),
                    for (final item in ranked.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: HorizonListRow(
                          title: Text(item['title']?.toString() ?? ''),
                          subtitle: Text(item['reason']?.toString() ?? ''),
                          trailing: Text('أولوية ${item['score']}'),
                        ),
                      ),
                  ])),
            const SizedBox(height: 12),
            const HorizonNotice(
                icon: Icons.privacy_tip_outlined,
                title: 'محرك محلي يشرح قراراته',
                body:
                    'لا يرسل بياناتك إلى الإنترنت، ولا يستخدم نموذج ذكاء اصطناعي توليدياً. إنشاء الخطة هنا اقتراح فقط؛ لا ينفذ تغييرات تلقائياً.'),
          ]),
        ),
        if (ranked.length > suggested.length) ...[
          const SizedBox(height: 14),
          Text('كل الأولويات (${ranked.length})',
              style: Theme.of(context).textTheme.titleLarge),
          for (final item in ranked.skip(suggested.length))
            HorizonListRow(
                title: Text(item['title']?.toString() ?? ''),
                subtitle: Text(item['reason']?.toString() ?? ''),
                trailing: Text('أولوية ${item['score']}')),
        ],
      ]),
    );
  }
}
