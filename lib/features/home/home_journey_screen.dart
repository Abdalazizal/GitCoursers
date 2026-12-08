import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../app/widgets/academy_select_field.dart';
import 'package:flutter/material.dart';
import 'widgets/educational_tools_header.dart';
import 'package:flutter/services.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/home/home_intelligence.dart';
import '../../core/home/home_journey.dart';
import '../../core/learning/study_duration.dart';
import '../../core/home/home_decisions.dart';
import '../../core/home/home_goals.dart';
import '../../core/home/home_focus.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/learning/assessment_insights.dart';
import '../../core/learning/content_links.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/learning/lesson_review_recommendations.dart';
import '../../core/learning/study_plan.dart';
import '../../core/storage/local_store.dart';
import 'home_focus_screen.dart';
import 'home_goals_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Single entry for the full 'what / study / check off / reflect' daily flow.
class HomeJourneyScreen extends StatefulWidget {
  const HomeJourneyScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<HomeJourneyScreen> createState() => _HomeJourneyScreenState();
}

class _HomeJourneyScreenState extends State<HomeJourneyScreen> {
  List<Map<String, dynamic>> journeys = [];
  List<Map<String, dynamic>> ranked = [];
  List<Map<String, dynamic>> availableGoals = [];
  String? goalId;
  List<Map<String, dynamic>> planTasks = [];
  String? planTaskId;
  List<Map<String, dynamic>> learningNodes = [];
  String? learningNodeId;
  List<Map<String, dynamic>> curriculumNodes = [];
  String? curriculumNodeId;
  String? error;
  bool busy = false;
  int minutes = 60;
  final TextEditingController _minutesInput = TextEditingController(text: '60');
  final TextEditingController _hoursInput = TextEditingController(text: '1');
  final TextEditingController _secondsInput = TextEditingController(text: '0');
  void _setMinutes(int value) {
    final updated = value.clamp(5, 480).toInt();
    _minutesInput.text = '${updated % 60}';
    _hoursInput.text = '${updated ~/ 60}';
    _secondsInput.text = '0';
    setState(() => minutes = updated);
  }

  String? selectedId;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _minutesInput.dispose();
    _hoursInput.dispose();
    _secondsInput.dispose();
    super.dispose();
  }

  void _load() {
    try {
      journeys = widget.store.readRecords(HomeJourney.key);
      if (HomeJourney.validate(journeys).isNotEmpty) {
        throw const FormatException('invalid journeys');
      }
      availableGoals = widget.store.readRecords(HomeGoals.key);
      if (HomeGoals.validate(availableGoals).isNotEmpty) {
        throw const FormatException('invalid goals');
      }
      if (goalId != null &&
          !availableGoals
              .any((g) => g['id'] == goalId && g['archived'] != true)) {
        goalId = null;
      }
      final tasks = widget.store.readRecords(StudyPlan.key);
      planTasks = tasks;
      if (planTaskId != null && !tasks.any((t) => t['id'] == planTaskId)) {
        planTaskId = null;
      }
      final nodes = widget.store.readRecords(LearningGraph.key);
      learningNodes = nodes
          .where((n) =>
              n['level'] is int && const [2, 3, 4, 5].contains(n['level']))
          .toList();
      if (learningNodeId != null &&
          !learningNodes.any((n) => n['id'] == learningNodeId)) {
        learningNodeId = null;
      }
      final academyNodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      if (AcademyCurriculum.validateNodes(academyNodes).isNotEmpty) {
        throw const FormatException('invalid academy curriculum');
      }
      curriculumNodes = academyNodes
          .where((n) =>
              n['archived'] != true &&
              const ['track', 'program', 'course', 'unit'].contains(n['type']))
          .toList();
      if (curriculumNodeId != null &&
          !curriculumNodes.any((n) => n['id'] == curriculumNodeId)) {
        curriculumNodeId = null;
      }
      final progress = widget.store.readRecords(LessonProgress.key);
      final assessments = widget.store.readRecords(AssessmentEngine.historyKey);
      if (StudyPlan.validate(tasks).isNotEmpty ||
          LearningGraph.validate(nodes).isNotEmpty ||
          LessonProgress.validate(progress).isNotEmpty) {
        throw const FormatException('invalid study data');
      }
      ranked = HomeDecisions.withGoals(
          ranked: HomeIntelligence.rank(
              tasks: tasks,
              nodes: nodes,
              progress: progress,
              subjects: AssessmentInsights.bySubject(assessments),
              reviewLessons: LessonReviewRecommendations.fromHistory(
                  history: assessments,
                  links: widget.store.readRecords(ContentLinks.key),
                  nodes: nodes),
              now: DateTime.now(),
              limit: 24),
          goals: widget.store.readRecords(HomeGoals.key),
          tasks: tasks,
          progress: progress,
          focus: widget.store.readRecords(HomeFocus.historyKey),
          assessments: assessments,
          now: DateTime.now());
      if (selectedId == null || !journeys.any((e) => e['id'] == selectedId)) {
        selectedId = journeys.isEmpty ? null : journeys.last['id'].toString();
      }
      error = null;
    } catch (_) {
      error = 'تعذرت قراءة بيانات الرحلة أو مصادر الدراسة. لم تتغير بياناتك.';
    }
  }

  void _toast(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> _save(List<Map<String, dynamic>> next) async {
    if (busy || error != null) return;
    setState(() => busy = true);
    try {
      final issues = HomeJourney.validate(next);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      await widget.store.writeRecords(HomeJourney.key, next);
      if (mounted) {
        setState(() {
          journeys = next;
          if (selectedId == null || !next.any((r) => r['id'] == selectedId)) {
            selectedId = next.isEmpty ? null : next.last['id'].toString();
          }
        });
      }
    } catch (e) {
      _toast('تعذر حفظ الرحلة الدراسية: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _create() async {
    final hours = int.tryParse(_hoursInput.text.trim());
    final mins = int.tryParse(_minutesInput.text.trim());
    final secs = int.tryParse(_secondsInput.text.trim());
    if (hours == null ||
        mins == null ||
        secs == null ||
        hours < 0 ||
        hours > 8 ||
        mins < 0 ||
        mins > 59 ||
        secs < 0 ||
        secs > 59) {
      _toast('أدخل الساعات (0–8)، والدقائق والثواني (0–59)');
      return;
    }
    final budgetSeconds = hours * 3600 + mins * 60 + secs;
    if (budgetSeconds < 300 || budgetSeconds > 28800) {
      _toast('الميزانية يجب أن تكون بين 5 دقائق و8 ساعات');
      return;
    }
    minutes = StudyDuration.roundedMinutes(budgetSeconds);
    if (ranked.isEmpty) {
      _toast('أضف مهاماً أو ابدأ دروساً قبل إنشاء رحلة.');
      return;
    }
    final draft = HomeJourney.draft(ranked,
        minutes: minutes,
        availableSeconds: budgetSeconds,
        goalId: goalId,
        planTaskId: planTaskId,
        learningNodeId: learningNodeId,
        curriculumNodeId: curriculumNodeId,
        now: DateTime.now());
    final steps = draft['steps'] as List;
    if (steps.isEmpty) {
      _toast('لا توجد خطوات مقترحة.');
      return;
    }
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => EducationalToolsDialog(
                title: const Text('تأكيد رحلة اليوم'),
                content: SizedBox(
                    width: 430,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(
                              'رحلة من ${steps.length} خطوات خلال ${StudyDuration.label(budgetSeconds)}. لا تغيّر المهام الأصلية.'),
                          const SizedBox(height: 10),
                          for (final raw in steps)
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Text(
                                    '• ${raw['title']} — ${StudyDuration.label(StudyDuration.seconds(Map<String, dynamic>.from(raw as Map)))}')),
                        ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('اعتماد الرحلة'))
                ]));
    if (confirmed != true || !mounted) return;
    await _save([...journeys, draft]);
    if (mounted && error == null) {
      setState(() => selectedId = draft['id'].toString());
    }
  }

  Future<void> _changePlanTask() async {
    final current = journeys.where((r) => r['id'] == selectedId).firstOrNull;
    if (current == null || busy) return;
    String? selected = current['planTaskId']?.toString();
    final chosen = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => EducationalToolsDialog(
                    title: const Text('ربط الرحلة بخطة دراسية'),
                    content: SizedBox(
                        width: 430,
                        child: AcademyDropdownFormField<String>(
                            isExpanded: true,
                            initialValue: selected ?? '',
                            decoration: const InputDecoration(
                                labelText: 'مهمة من الخطة'),
                            items: [
                              const DropdownMenuItem(
                                  value: '', child: Text('دون ارتباط')),
                              for (final task in planTasks)
                                DropdownMenuItem(
                                    value: task['id'].toString(),
                                    child: Text(task['title'].toString(),
                                        overflow: TextOverflow.ellipsis))
                            ],
                            onChanged: (value) =>
                                update(() => selected = value))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, selected ?? ''),
                          child: const Text('حفظ الارتباط'))
                    ])));
    if (chosen == null || !mounted) return;
    try {
      await _save(HomeJourney.linkPlanTask(journeys, current['id'].toString(),
          chosen.isEmpty ? null : chosen, planTasks));
    } catch (e) {
      _toast('تعذر ربط الخطة: ${describeError(e)}');
    }
  }

  Future<void> _changeLearningNode() async {
    final current = journeys.where((r) => r['id'] == selectedId).firstOrNull;
    if (current == null || busy || error != null) return;
    String choice = current['learningNodeId']?.toString() ?? '';
    final options = <String, String>{
      '': 'دون ارتباط بمسار أو دورة',
      for (final node in learningNodes)
        node['id'].toString():
            '${LearningGraph.levels[node['level'] as int]} • ${node['title']}',
    };
    if (!options.containsKey(choice)) choice = '';
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => EducationalToolsDialog(
                    title: const Text('ربط الرحلة بمصدر تعليمي'),
                    content: SizedBox(
                        width: 440,
                        child: AcademySelectField<String>(
                            label: 'المسار أو الدورة أو الوحدة أو الدرس',
                            icon: Icons.account_tree_outlined,
                            value: choice,
                            options: options,
                            onChanged: (v) {
                              if (v != null) update(() => choice = v);
                            })),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('حفظ الارتباط'))
                    ])));
    if (accepted != true || !mounted) return;
    try {
      await _save(HomeJourney.linkLearningNode(
          journeys,
          current['id'].toString(),
          choice.isEmpty ? null : choice,
          learningNodes));
    } catch (e) {
      _toast('تعذر ربط المصدر التعليمي: ${describeError(e)}');
    }
  }

  Future<void> _changeCurriculumNode() async {
    final current = journeys.where((r) => r['id'] == selectedId).firstOrNull;
    if (current == null || busy || error != null) return;
    String choice = current['curriculumNodeId']?.toString() ?? '';
    final options = <String, String>{
      '': 'دون ارتباط ببرنامج أكاديمي',
      for (final node in curriculumNodes)
        node['id'].toString():
            '${AcademyCurriculum.titles[node['type']] ?? 'محتوى'} • ${node['title']}',
    };
    if (!options.containsKey(choice)) choice = '';
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => EducationalToolsDialog(
                    title: const Text('ربط الرحلة ببرنامج أكاديمي'),
                    content: SizedBox(
                        width: 440,
                        child: AcademySelectField<String>(
                            label: 'البرنامج أو المسار أو الدورة أو الوحدة',
                            icon: Icons.school_outlined,
                            value: choice,
                            options: options,
                            onChanged: (v) {
                              if (v != null) update(() => choice = v);
                            })),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('حفظ الارتباط'))
                    ])));
    if (accepted != true || !mounted) return;
    try {
      await _save(HomeJourney.linkCurriculumNode(
          journeys,
          current['id'].toString(),
          choice.isEmpty ? null : choice,
          curriculumNodes));
    } catch (e) {
      _toast('تعذر ربط البرنامج الأكاديمي: ${describeError(e)}');
    }
  }

  Future<void> _mark(String journeyId, String stepId, bool done) async {
    if (error != null) return;
    try {
      await _save(HomeJourney.setStep(
          journeys, journeyId, stepId, done, DateTime.now()));
    } catch (e) {
      _toast('تعذر تحديث الخطوة: ${describeError(e)}');
    }
  }

  Future<void> _editSelected() async {
    final current =
        journeys.where((row) => row['id'] == selectedId).firstOrNull;
    if (current == null || busy || error != null) return;
    final title = TextEditingController(text: current['title'].toString());
    final budget = StudyDuration.seconds(current);
    final hours = TextEditingController(text: '${budget ~/ 3600}');
    final mins = TextEditingController(text: '${(budget % 3600) ~/ 60}');
    final secs = TextEditingController(text: '${budget % 60}');
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title],
              child: EducationalToolsDialog(
                  title: const Text('تعديل الرحلة الدراسية'),
                  content: SizedBox(
                      width: 420,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        TextField(
                            controller: title,
                            maxLength: 140,
                            decoration:
                                const InputDecoration(labelText: 'اسم الرحلة')),
                        const SizedBox(height: 12),
                        const Text('الميزانية الجديدة — ساعات ودقائق وثوانٍ'),
                        const SizedBox(height: 8),
                        Row(children: [
                          for (final entry in <(String, TextEditingController)>[
                            ('ساعة', hours),
                            ('دقيقة', mins),
                            ('ثانية', secs),
                          ]) ...[
                            Expanded(
                                child: TextField(
                                    controller: entry.$2,
                                    textAlign: TextAlign.center,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short),
                                      FilteringTextInputFormatter.digitsOnly
                                    ],
                                    decoration: InputDecoration(
                                        labelText: entry.$1,
                                        border: const OutlineInputBorder()))),
                            const SizedBox(width: 6),
                          ],
                        ]),
                        const SizedBox(height: 8),
                        const Text(
                            'لا يمكن تقليل الميزانية إلى أقل من مجموع مدد الخطوات الموجودة.'),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حفظ التعديلات'))
                  ])));
      if (accepted != true || !mounted) return;
      final h = int.tryParse(hours.text.trim());
      final m = int.tryParse(mins.text.trim());
      final sec = int.tryParse(secs.text.trim());
      if (h == null ||
          m == null ||
          sec == null ||
          h < 0 ||
          h > 8 ||
          m < 0 ||
          m > 59 ||
          sec < 0 ||
          sec > 59) {
        _toast('تحقق من حقول الساعات والدقائق والثواني');
        return;
      }
      await _save(HomeJourney.updateDetails(journeys, current['id'].toString(),
          title: title.text, budgetSeconds: h * 3600 + m * 60 + sec));
    } catch (e) {
      _toast('تعذر تعديل الرحلة: ${describeError(e)}');
    } finally {
      title.dispose();
      hours.dispose();
      mins.dispose();
      secs.dispose();
    }
  }

  Future<void> _changeGoal() async {
    final current =
        journeys.where((row) => row['id'] == selectedId).firstOrNull;
    if (current == null || busy || error != null) return;
    String choice = current['goalId']?.toString() ?? '';
    final options = <String, String>{
      '': 'بدون هدف مرتبط',
      for (final goal in availableGoals)
        if (goal['archived'] != true || goal['id'] == choice)
          goal['id'].toString(): goal['title'].toString(),
    };
    if (!options.containsKey(choice)) choice = '';
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, change) => EducationalToolsDialog(
                  title: const Text('ربط الرحلة بهدف تعليمي'),
                  content: SizedBox(
                      width: 420,
                      child: AcademySelectField<String>(
                        label: 'الهدف الذي تقيس الرحلة تقدمه',
                        icon: Icons.flag_outlined,
                        value: choice,
                        options: options,
                        onChanged: (value) {
                          if (value != null) change(() => choice = value);
                        },
                      )),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حفظ الربط')),
                  ],
                )));
    if (accepted != true || !mounted) return;
    try {
      await _save(HomeJourney.linkGoal(
          journeys, current['id'].toString(), choice.isEmpty ? null : choice));
    } catch (e) {
      _toast('تعذر تحديث ارتباط الهدف: ${describeError(e)}');
    }
  }

  Future<void> _deleteSelected() async {
    final id = selectedId;
    if (id == null || busy || error != null) return;
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => EducationalToolsDialog(
                title: const Text('حذف الرحلة المحفوظة؟'),
                content: const Text(
                    'سيتم حذف الرحلة وخطواتها فقط. لن تُحذف المهام والدروس وجلسات التركيز الأصلية.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف الرحلة'))
                ]));
    if (confirmed != true || !mounted) return;
    try {
      await _save(HomeJourney.delete(journeys, id));
    } catch (e) {
      _toast('تعذر حذف الرحلة: ${describeError(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = journeys.where((r) => r['id'] == selectedId).firstOrNull;
    final steps = current?['steps'] is List ? current!['steps'] as List : [];
    final done = current == null ? 0 : HomeJourney.doneCount(current);
    return Scaffold(
        appBar:
            AcademyAppBar(title: const Text('يومي الدراسي الذكي'), actions: [
          IconButton(
              tooltip: 'تحديث',
              onPressed: () => setState(_load),
              icon: const Icon(Icons.refresh))
        ]),
        body: HorizonListView.children(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
            children: [
              EducationalToolsHeader(
                  title: 'يومي الدراسي الذكي',
                  description:
                      'رحلات مقترحة من مهامك وتقدمك الفعلي؛ أنت من يعتمد الخطوات ويسجل إنجازها.',
                  icon: Icons.route_outlined,
                  countLabel:
                      'الرحلات المحفوظة: ${journeys.length} • الأولويات المتاحة: ${ranked.length}'),
              if (error != null)
                EducationalToolsFeedback(message: error!, isError: true),
              if (error == null) ...[
                Text('أنشئ رحلة جديدة',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                EducationalToolsSection(
                    title: 'إعداد الرحلة والوقت',
                    icon: Icons.schedule_outlined,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                              'ميزانية اليوم الدراسي — ساعات ودقائق وثوانٍ',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          const Text(
                              'تحكم دقيق بالمدة؛ الحد من 5 دقائق إلى 8 ساعات.'),
                          const SizedBox(height: 6),
                          const Text(
                              'المدة ميزانية قصوى للرحلة وليست وعدًا بملء كل ثانية؛ تُراجع الخطوات قبل الاعتماد.'),
                          const SizedBox(height: 12),
                          if (availableGoals
                              .any((g) => g['archived'] != true)) ...[
                            AcademySelectField<String>(
                                label: 'اربط الرحلة بهدف تعليمي (اختياري)',
                                icon: Icons.flag_outlined,
                                value: goalId,
                                options: {
                                  '': 'دون هدف مرتبط',
                                  for (final g in availableGoals
                                      .where((g) => g['archived'] != true))
                                    g['id'].toString(): g['title'].toString()
                                },
                                onChanged: (v) => setState(() => goalId =
                                    v == null || v.isEmpty ? null : v)),
                            const SizedBox(height: 12),
                          ],
                          if (planTasks.isNotEmpty) ...[
                            AcademySelectField<String>(
                                label: 'مهمة الخطة الدراسية (اختياري)',
                                icon: Icons.event_note_outlined,
                                value: planTaskId,
                                options: {
                                  '': 'دون ارتباط',
                                  for (final t in planTasks)
                                    t['id'].toString(): t['title'].toString()
                                },
                                onChanged: (v) => setState(() => planTaskId =
                                    v == null || v.isEmpty ? null : v)),
                            const SizedBox(height: 12),
                          ],
                          if (learningNodes.isNotEmpty) ...[
                            AcademySelectField<String>(
                                label: 'المسار أو الدورة أو الوحدة (اختياري)',
                                icon: Icons.account_tree_outlined,
                                value: learningNodeId,
                                options: {
                                  '': 'دون ارتباط',
                                  for (final n in learningNodes)
                                    n['id'].toString():
                                        '${LearningGraph.levels[n['level'] as int]} • ${n['title']}'
                                },
                                onChanged: (v) => setState(() =>
                                    learningNodeId =
                                        v == null || v.isEmpty ? null : v)),
                            const SizedBox(height: 12),
                          ],
                          if (curriculumNodes.isNotEmpty) ...[
                            AcademySelectField<String>(
                                label: 'برنامج الأكاديمية المستقل (اختياري)',
                                icon: Icons.school_outlined,
                                value: curriculumNodeId,
                                options: {
                                  '': 'دون ارتباط',
                                  for (final n in curriculumNodes)
                                    n['id'].toString():
                                        '${AcademyCurriculum.titles[n['type']] ?? 'محتوى'} • ${n['title']}'
                                },
                                onChanged: (v) => setState(() =>
                                    curriculumNodeId =
                                        v == null || v.isEmpty ? null : v)),
                            const SizedBox(height: 12),
                          ],
                          Row(children: [
                            for (final entry
                                in <(String, TextEditingController)>[
                              ('ساعة', _hoursInput),
                              ('دقيقة', _minutesInput),
                              ('ثانية', _secondsInput),
                            ]) ...[
                              Expanded(
                                  child: TextField(
                                      controller: entry.$2,
                                      textAlign: TextAlign.center,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short),
                                        FilteringTextInputFormatter.digitsOnly
                                      ],
                                      decoration: InputDecoration(
                                          labelText: entry.$1,
                                          border: const OutlineInputBorder()))),
                              const SizedBox(width: 8),
                            ],
                          ]),
                          const SizedBox(height: 10),
                          Wrap(spacing: 7, runSpacing: 7, children: [
                            for (final value in [25, 45, 60, 90, 120, 180])
                              ActionChip(
                                  label: Text('$value دقيقة'),
                                  onPressed: () => _setMinutes(value)),
                          ]),
                        ])),
                FilledButton.icon(
                    onPressed: busy ? null : _create,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('جهز رحلتي من البيانات الفعلية')),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                HomeGoalsScreen(store: widget.store))),
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('أهدافي التعليمية')),
                if (journeys.isEmpty && error == null)
                  const EducationalToolsEmptyState(
                      title: 'لم تنشئ رحلة دراسية بعد',
                      message:
                          'اختر ميزانية وقتك ثم جهّز رحلة من مهامك ودروسك المسجلة.',
                      icon: Icons.route_outlined),
                if (journeys.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  AcademySelectField<String>(
                      label: 'رحلة محفوظة',
                      icon: Icons.route_outlined,
                      value: selectedId,
                      options: {
                        for (final r in journeys.reversed.take(100))
                          r['id'].toString(): r['title'].toString()
                      },
                      onChanged: (id) => setState(() => selectedId = id)),
                  const SizedBox(height: 8),
                  EducationalToolsActions(children: [
                    TextButton.icon(
                        onPressed: busy ? null : _editSelected,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('تعديل الرحلة')),
                    TextButton.icon(
                        onPressed: busy ? null : _changeGoal,
                        icon: const Icon(Icons.flag_outlined),
                        label: const Text('ربط الهدف')),
                    TextButton.icon(
                        onPressed: busy ? null : _changePlanTask,
                        icon: const Icon(Icons.event_note_outlined),
                        label: const Text('ربط الخطة')),
                    TextButton.icon(
                        onPressed: busy ? null : _changeLearningNode,
                        icon: const Icon(Icons.account_tree_outlined),
                        label: const Text('ربط المسار')),
                    TextButton.icon(
                        onPressed: busy ? null : _changeCurriculumNode,
                        icon: const Icon(Icons.school_outlined),
                        label: const Text('ربط البرنامج')),
                    TextButton.icon(
                        onPressed: busy ? null : _deleteSelected,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('حذف الرحلة')),
                  ]),
                  if (current != null && current['goalId'] != null)
                    Text(
                        'الهدف المرتبط: ${availableGoals.where((g) => g['id'] == current['goalId']).map((g) => g['title']).firstOrNull ?? 'هدف محذوف'}'),
                  if (current != null && current['planTaskId'] != null)
                    Text(
                        'مهمة الخطة المرتبطة: ${planTasks.where((t) => t['id'] == current['planTaskId']).map((t) => t['title']).firstOrNull ?? 'مهمة غير موجودة'}'),
                  if (current != null && current['curriculumNodeId'] != null)
                    Text(
                        'برنامج الأكاديمية: ${curriculumNodes.where((n) => n['id'] == current['curriculumNodeId']).map((n) => n['title']).firstOrNull ?? 'مصدر مفقود'}'),
                  if (current != null && current['learningNodeId'] != null)
                    Text(
                        'المصدر التعليمي: ${learningNodes.where((n) => n['id'] == current['learningNodeId']).map((n) => n['title']).firstOrNull ?? 'مصدر مفقود'}'),
                  if (current != null)
                    Text(
                        'ميزانية الرحلة: ${StudyDuration.label(StudyDuration.seconds(current))}',
                        style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 14),
                  Text('أكملت $done من ${steps.length} خطوات',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                      value: steps.isEmpty ? 0 : done / steps.length,
                      minHeight: 9),
                  const SizedBox(height: 14),
                  for (final raw in steps)
                    Builder(builder: (context) {
                      final step = Map<String, dynamic>.from(raw as Map);
                      final done = step['done'] == true;
                      return EducationalToolsCard(
                          padding: EdgeInsets.zero,
                          child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(children: [
                                CheckboxListTile(
                                    value: done,
                                    onChanged: busy
                                        ? null
                                        : (v) => _mark(
                                            current!['id'].toString(),
                                            step['id'].toString(),
                                            v == true),
                                    title: Text(step['title'].toString()),
                                    subtitle: Text(
                                        '${StudyDuration.label(StudyDuration.seconds(Map<String, dynamic>.from(step as Map)))} • ${step['reason'] ?? ''}\n'
                                        'إنجاز الخطوة مستقل عن إنجاز المهمة أو الدرس الأصلي.')),
                                if (!done)
                                  Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: FilledButton.tonalIcon(
                                          onPressed: () async {
                                            await Navigator.push(
                                                context,
                                                MaterialPageRoute<void>(
                                                    builder: (_) => HomeFocusScreen(
                                                        store: widget.store,
                                                        suggestedTitle:
                                                            step['title']
                                                                .toString(),
                                                        suggestedTaskId: step[
                                                                    'type'] ==
                                                                'task'
                                                            ? step['sourceId']
                                                                .toString()
                                                            : null)));
                                            if (mounted) setState(_load);
                                          },
                                          icon: const Icon(Icons.play_arrow),
                                          label:
                                              const Text('ابدأ جلسة تركيز'))),
                              ])));
                    }),
                ],
                if (journeys.isEmpty)
                  HorizonEmptyState(
                      icon: Icons.info_outline,
                      title: 'لا توجد رحلة محفوظة',
                      body:
                          'اعتمد مقترحاً لتبدأ خطوات يومك؛ تستطيع تغييره لاحقاً.'),
                const SizedBox(height: 12),
                Text(
                    'المقترحات تعتمد على قواعد قابلة للتفسير وليست على ذكاء اصطناعي توليدي.',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ]));
  }
}
