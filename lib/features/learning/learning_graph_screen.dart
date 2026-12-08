import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../core/learning/task_completion.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/home/home_progress_coordinator.dart';
import '../../core/learning/path_insights.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/plan_calendar_bridge.dart';
import '../../core/learning/plan_session_sync.dart';
import '../../core/learning/plan_adherence.dart';
import '../../core/learning/weekly_plan_report.dart';
import '../../core/learning/study_planner.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

class LearningGraphScreen extends StatefulWidget {
  const LearningGraphScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<LearningGraphScreen> createState() => _LearningGraphScreenState();
}

class _LearningGraphScreenState extends State<LearningGraphScreen> {
  late final List<Map<String, dynamic>> nodes;
  List<Map<String, dynamic>> progress = [];
  String query = '';
  List<Map<String, dynamic>> plan = [];
  int dailyMinutes = 60;
  int planDays = 7;
  final TextEditingController dailyMinutesInput =
      TextEditingController(text: '60');
  final TextEditingController planDaysInput = TextEditingController(text: '7');
  String? selectedPath;
  DateTime reportWeek = DateTime.now();
  bool readOnly = false;
  String? error;

  @override
  void initState() {
    super.initState();
    try {
      nodes = widget.store.readRecords(LearningGraph.key);
      progress = widget.store.readRecords(LessonProgress.key);
      plan = widget.store.readRecords(StudyPlan.key);
      final planIssues = StudyPlan.validate(plan);
      if (planIssues.isNotEmpty) {
        readOnly = true;
        error = planIssues.first;
      }
      final progressIssues = LessonProgress.validate(progress);
      if (progressIssues.isNotEmpty) {
        readOnly = true;
        error = progressIssues.first;
      }
      final issues = LearningGraph.validate(nodes);
      if (issues.isNotEmpty) {
        readOnly = true;
        error = issues.first;
      }
    } catch (e) {
      nodes = [];
      readOnly = true;
      error = 'تعذرت قراءة بيانات المسارات: ${describeError(e)}';
    }
  }

  @override
  void dispose() {
    dailyMinutesInput.dispose();
    planDaysInput.dispose();
    super.dispose();
  }

  void _applyPlanOptions() {
    final days = int.tryParse(planDaysInput.text.trim());
    final minutes = int.tryParse(dailyMinutesInput.text.trim());
    if (days == null ||
        days < 1 ||
        days > 90 ||
        minutes == null ||
        minutes < 10 ||
        minutes > 480) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('أيام الخطة من 1 إلى 90، والدقائق اليومية من 10 إلى 480.')));
      return;
    }
    setState(() {
      planDays = days;
      dailyMinutes = minutes;
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> save() async {
    final issues = LearningGraph.validate(nodes);
    if (issues.isNotEmpty) {
      setState(() => error = issues.first);
      return;
    }
    try {
      await widget.store.writeRecords(LearningGraph.key, nodes);
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = 'فشل الحفظ: ${describeError(e)}');
    }
  }

  Future<void> updateProgress(String id, int status) async {
    if (readOnly) return;
    try {
      final updated = await HomeProgressCoordinator.commit(
          store: widget.store,
          nodes: nodes,
          before: progress,
          nodeId: id,
          status: status);
      if (mounted) {
        setState(() {
          progress = updated;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر حفظ التقدم: ${describeError(e)}');
      }
    }
  }

  Future<void> generatePlan() async {
    if (readOnly) return;
    final draft = StudyPlan.generate(nodes, progress,
        rootId: selectedPath,
        start: DateTime.now(),
        days: planDays,
        dailyMinutes: dailyMinutes,
        minutesPerItem: dailyMinutes < 30 ? dailyMinutes : 30);
    final approved = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('اعتماد خطة الدراسة'),
                content: Text(
                    'ستُستبدل الخطة المحفوظة بخطة من ${draft.length} عنصر. لا تتغير حالات إنجاز الدروس.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('اعتماد'))
                ]));
    if (approved != true) return;
    try {
      await widget.store.writeRecords(StudyPlan.key, draft);
      if (mounted) {
        setState(() {
          plan = draft;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'فشل حفظ الخطة: ${describeError(e)}');
    }
  }

  Future<void> refreshPlan() async {
    try {
      final current = widget.store.readRecords(StudyPlan.key);
      final sessions = widget.store.readRecords(StudyPlanner.sessionsKey);
      final synced = PlanSessionSync.reconcile(current, sessions);
      await widget.store.writeRecords(StudyPlan.key, synced);
      if (mounted) {
        setState(() {
          plan = synced;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر تحديث تقدم الخطة: ${describeError(e)}');
      }
    }
  }

  Future<void> togglePlan(Map<String, dynamic> row, bool done) async {
    if (readOnly) return;
    final updated = plan
        .map((r) => r['id'] == row['id']
            ? TaskCompletion.update(r, done)
            : Map<String, dynamic>.from(r))
        .toList();
    try {
      await widget.store.writeRecords(StudyPlan.key, updated);
      if (mounted) {
        setState(() {
          plan = updated;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'فشل حفظ الإنجاز: ${describeError(e)}');
      }
    }
  }

  Future<void> applyCompletedPlanToLessons() async {
    if (readOnly) return;
    final completed = plan.where((row) => row['done'] == true).toList();
    final validIds = nodes.map((n) => n['id'].toString()).toSet();
    final ids = completed
        .map((r) => r['nodeId']?.toString() ?? '')
        .where(validIds.contains)
        .toSet();
    if (ids.isEmpty) return;
    final approved = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('اعتماد إنجاز الدروس'),
                content: Text(
                    'سيتم تسجيل ${ids.length} عنصر تعليمي كمكتمل بناءً على مهام الخطة. هذا الإجراء لا يقيّم مستوى الفهم تلقائياً.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('اعتماد'))
                ]));
    if (approved != true) return;
    try {
      var next = progress.map((e) => Map<String, dynamic>.from(e)).toList();
      for (final id in ids) {
        next = await HomeProgressCoordinator.commit(
            store: widget.store,
            nodes: nodes,
            before: next,
            nodeId: id,
            status: 2);
      }
      if (mounted) {
        setState(() {
          progress = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر تحديث تقدم الدروس: ${describeError(e)}');
      }
    }
  }

  Future<void> exportPlanToCalendar() async {
    if (readOnly || plan.isEmpty) return;
    try {
      final existing = widget.store.readRecords(StudyPlanner.sessionsKey);
      final merged = PlanCalendarBridge.merge(existing, plan);
      final added = merged.length - existing.length;
      if (added == 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('جميع مهام الخطة موجودة بالفعل في التقويم')));
        }
        return;
      }
      final approved = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('إضافة مهام الخطة إلى التقويم'),
                  content: Text(
                      'ستُضاف $added جلسة عند الساعة 5 مساءً حسب تاريخ كل مهمة. لن تُحذف المواعيد الحالية. يمكنك تعديل الوقت من التقويم لاحقاً.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('إضافة'))
                  ]));
      if (approved != true) return;
      await widget.store.writeRecords(StudyPlanner.sessionsKey, merged);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'تمت إضافة $added جلسة. افتح التقويم لمزامنة إشعارات الهاتف.')));
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => error = 'تعذر نقل الخطة إلى التقويم: ${describeError(e)}');
      }
    }
  }

  Future<void> edit([Map<String, dynamic>? existing]) async {
    if (readOnly) return;
    final title =
        TextEditingController(text: existing?['title']?.toString() ?? '');
    final description =
        TextEditingController(text: existing?['description']?.toString() ?? '');
    final recordId =
        TextEditingController(text: existing?['recordId']?.toString() ?? '');
    var level = existing?['level'] is int ? existing!['level'] as int : 0;
    String parent = existing?['parentId']?.toString() ?? '';
    final options = nodes.where((n) => n['id'] != existing?['id']).toList();
    try {
      final ok = await horizonShowDialog<bool>(
          context: context,
          builder: (context) => DiscardChangesGuard(
              controllers: [title, description, recordId],
              child: StatefulBuilder(
                  builder: (context, refresh) => AlertDialog(
                        title: Text(existing == null
                            ? 'إضافة عنصر معرفي'
                            : 'تعديل العنصر'),
                        content: SizedBox(
                            width: 560,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: title,
                                      decoration: const InputDecoration(
                                          labelText: 'العنوان *')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: description,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                          labelText: 'الوصف وأهداف التعلم')),
                                  AcademySelectField<int>(
                                      label: 'نوع العنصر',
                                      value: level,
                                      icon: Icons.account_tree_outlined,
                                      options: {
                                        for (var i = 0;
                                            i < LearningGraph.levels.length;
                                            i++)
                                          i: LearningGraph.levels[i]
                                      },
                                      onChanged: (value) =>
                                          refresh(() => level = value ?? 0)),
                                  AcademySelectField<String>(
                                      label: 'العنصر الأب',
                                      value: parent,
                                      icon: Icons.account_tree_rounded,
                                      options: {
                                        '': 'بدون أب (جذر)',
                                        for (final n in options.where((n) =>
                                            n['level'] is int &&
                                            (n['level'] as int) < level))
                                          n['id'] as String:
                                              n['title'].toString()
                                      },
                                      onChanged: (value) =>
                                          refresh(() => parent = value ?? '')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: recordId,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'معرّف سجل مرتبط (اختياري)')),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('حفظ'))
                        ],
                      ))));
      if (ok != true || !mounted) return;
      if (title.text.trim().isEmpty) {
        setState(() => error = 'العنوان مطلوب');
        return;
      }
      final id = existing?['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString();
      final candidate = <String, dynamic>{
        ...?existing,
        'id': id,
        'title': title.text.trim(),
        'description': description.text.trim(),
        'level': level,
        'parentId': parent,
        'recordId': recordId.text.trim(),
        'updatedAt': DateTime.now().toIso8601String()
      };
      final proposed = nodes.map((n) => n['id'] == id ? candidate : n).toList();
      if (existing == null) proposed.add(candidate);
      final issues = LearningGraph.validate(proposed);
      if (issues.isNotEmpty) {
        setState(() => error = issues.first);
        return;
      }
      setState(() {
        nodes
          ..clear()
          ..addAll(proposed);
        error = null;
      });
      await save();
    } finally {
      title.dispose();
      description.dispose();
      recordId.dispose();
    }
  }

  Future<void> delete(Map<String, dynamic> node) async {
    if (readOnly) return;
    final children = LearningGraph.descendants(nodes, node['id'].toString());
    if (children.isNotEmpty) {
      setState(() => error =
          'لا يمكن حذف عنصر يحتوي على ${children.length} عناصر فرعية؛ انقلها أو احذفها أولاً');
      return;
    }
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد الحذف'),
                content: Text('حذف «${node['title']}»؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (ok != true) return;
    setState(() => nodes.removeWhere((n) => n['id'] == node['id']));
    await save();
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final n in nodes) n['id'].toString(): n};
    final scopeIds = selectedPath == null
        ? null
        : {
            selectedPath!,
            ...LearningGraph.descendants(nodes, selectedPath!)
                .map((n) => n['id'].toString())
          };
    final visible = nodes
        .where((n) =>
            (scopeIds == null || scopeIds.contains(n['id'].toString())) &&
            '${n['title']} ${n['description']}'
                .toLowerCase()
                .contains(query.toLowerCase()))
        .toList();
    final cards = PathInsights.pathCards(nodes, progress);
    final priorities =
        PathInsights.priorities(nodes, progress, rootId: selectedPath);
    visible.sort((a, b) => (a['level'] as int).compareTo(b['level'] as int));
    final stats = LessonProgress.counts(nodes, progress);
    final adherence = readOnly ? null : PlanAdherence.calculate(plan);
    final weekly =
        readOnly ? null : WeeklyPlanReport.calculate(plan, weekOf: reportWeek);
    final progressById = {
      for (final r in progress) r['id'].toString(): r['status']
    };
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('خريطة المعرفة والمسارات'),
            bottom: const HorizonAppBarAccent()),
        floatingActionButton: autoHideFab(readOnly
            ? null
            : FloatingActionButton.extended(
                onPressed: () => edit(),
                icon: const Icon(Icons.add),
                label: const Text('إضافة مسار أو عنصر'))),
        body: HorizonListView
            .children(padding: const EdgeInsets.all(16), children: [
          const HorizonHero(
              title: 'خريطة المعرفة والمسارات',
              subtitle:
                  'اربط العلوم بالتخصصات والمسارات والدورات والدروس والتجارب والتقييمات والكفاءات. جميع البيانات محلية وقابلة للتعديل.',
              icon: Icons.account_tree_outlined),
          const SizedBox(height: 12),
          if (error != null)
            HorizonPanel(
                padding: EdgeInsets.zero,
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                    padding: const EdgeInsets.all(12), child: Text(error!))),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              onChanged: (v) => setState(() => query = v),
              decoration: const InputDecoration(
                  labelText: 'ابحث في خريطة المعرفة',
                  prefixIcon: Icon(Icons.search))),
          const SizedBox(height: 12),
          const HorizonSectionHeader(
              title: 'خطة الدراسة الأسبوعية', icon: Icons.event_note_outlined),
          HorizonPanel(
              padding: EdgeInsets.zero,
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    AcademySelectField<int>(
                        label: 'عدد أيام الخطة',
                        value: planDays,
                        icon: Icons.calendar_view_week_outlined,
                        options: {
                          for (final n in [7, 14, 30]) n: '$n يوم',
                          if (!const [7, 14, 30].contains(planDays))
                            planDays: '$planDays يوم · مخصص'
                        },
                        onChanged: (v) => setState(() {
                              planDays = v ?? 7;
                              planDaysInput.text = '$planDays';
                            })),
                    AcademySelectField<int>(
                        label: 'الدقائق اليومية',
                        value: dailyMinutes,
                        icon: Icons.timer_outlined,
                        options: {
                          for (final n in [30, 60, 90, 120]) n: '$n دقيقة',
                          if (!const [30, 60, 90, 120].contains(dailyMinutes))
                            dailyMinutes: '$dailyMinutes دقيقة · مخصص'
                        },
                        onChanged: (v) => setState(() {
                              dailyMinutes = v ?? 60;
                              dailyMinutesInput.text = '$dailyMinutes';
                            })),
                    const SizedBox(height: 8),
                    LayoutBuilder(
                        builder: (context, box) =>
                            Wrap(spacing: 10, runSpacing: 10, children: [
                              SizedBox(
                                  width: box.maxWidth < 450
                                      ? box.maxWidth
                                      : (box.maxWidth - 10) / 2,
                                  child: TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: planDaysInput,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText: 'عدد الأيام المخصص',
                                          helperText: '1–90 يوم',
                                          prefixIcon:
                                              Icon(Icons.date_range_outlined)),
                                      onSubmitted: (_) => _applyPlanOptions())),
                              SizedBox(
                                  width: box.maxWidth < 450
                                      ? box.maxWidth
                                      : (box.maxWidth - 10) / 2,
                                  child: TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: dailyMinutesInput,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText: 'الدقائق اليومية المخصصة',
                                          helperText: '10–480 دقيقة',
                                          prefixIcon:
                                              Icon(Icons.timer_outlined)),
                                      onSubmitted: (_) => _applyPlanOptions())),
                            ])),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                        onPressed: readOnly ? null : _applyPlanOptions,
                        icon: const Icon(Icons.tune_rounded),
                        label: const Text('تطبيق خيارات الخطة')),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                        onPressed: readOnly
                            ? null
                            : () {
                                _applyPlanOptions();
                                if (int.tryParse(planDaysInput.text.trim()) ==
                                        planDays &&
                                    int.tryParse(
                                            dailyMinutesInput.text.trim()) ==
                                        dailyMinutes) {
                                  generatePlan();
                                }
                              },
                        icon: const Icon(Icons.event_note),
                        label: const Text('إنشاء خطة من العناصر غير المكتملة')),
                    Text(
                        'الخطة مستقلة عن جدول المواعيد والتنبيهات؛ لا تُنشئ إشعارات تلقائياً.'),
                    Text(
                        'إنجاز الخطة: ${StudyPlan.summary(plan)['done']} / ${plan.length}'),
                    if (adherence != null && plan.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                          'نسبة إنجاز الخطة: ${adherence['completionPercent']}%'),
                      LinearProgressIndicator(
                          value: adherence['completionPercent']! / 100),
                      const SizedBox(height: 8),
                      Text(
                          'الالتزام بالمهام المستحقة حتى اليوم: ${adherence['adherencePercent']}% (${adherence['dueCompleted']} من ${adherence['due']})'),
                      LinearProgressIndicator(
                          value: adherence['adherencePercent']! / 100),
                      Text(
                          'متأخرة: ${adherence['overdue']} • قادمة: ${adherence['upcoming']}'),
                      Text(
                          'دقائق الدراسة المخططة: ${adherence['plannedMinutes']} • المنجزة بحسب المهام: ${adherence['completedMinutes']} • المتبقية: ${adherence['remainingMinutes']}'),
                      const Text(
                          'مؤشر الالتزام يعتمد على تاريخ المهمة وحالتها الحالية، وليس وقت إنجازها الفعلي.'),
                    ],
                    if (plan.isNotEmpty)
                      TextButton.icon(
                          onPressed: readOnly ? null : refreshPlan,
                          icon: const Icon(Icons.sync),
                          label: const Text('تحديث الإنجاز من التقويم')),
                    if (plan.isNotEmpty)
                      OutlinedButton.icon(
                          onPressed: readOnly ? null : exportPlanToCalendar,
                          icon: const Icon(Icons.event_available),
                          label: const Text('إضافة مهام الخطة إلى التقويم')),
                    if (plan.any((row) => row['done'] == true))
                      OutlinedButton.icon(
                          onPressed:
                              readOnly ? null : applyCompletedPlanToLessons,
                          icon: const Icon(Icons.school),
                          label: const Text(
                              'اعتماد المهام المنجزة في تقدم الدروس')),
                    for (final row in plan.take(30))
                      CheckboxListTile(
                          dense: true,
                          value: row['done'] == true,
                          onChanged: readOnly
                              ? null
                              : (v) => togglePlan(row, v ?? false),
                          title: Text(row['title'].toString()),
                          subtitle:
                              Text('${row['date']} • ${row['minutes']} دقيقة')),
                    if (plan.length > 30)
                      Text('تُعرض أول 30 مهمة من أصل ${plan.length}'),
                  ]))),
          const HorizonSectionHeader(
              title: 'التقرير الأسبوعي للخطة', icon: Icons.insights_outlined),
          if (weekly != null)
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            IconButton(
                                tooltip: 'الأسبوع السابق',
                                onPressed: () => setState(() => reportWeek =
                                    reportWeek
                                        .subtract(const Duration(days: 7))),
                                icon: const Icon(Icons.chevron_right)),
                            Expanded(
                                child: Text(
                                    '${weekly['start']} — ${DateTime.parse(weekly['endExclusive'] as String).subtract(const Duration(days: 1)).toIso8601String().substring(0, 10)}',
                                    textAlign: TextAlign.center)),
                            IconButton(
                                tooltip: 'الأسبوع التالي',
                                onPressed: () => setState(() => reportWeek =
                                    reportWeek.add(const Duration(days: 7))),
                                icon: const Icon(Icons.chevron_left)),
                          ]),
                          Text(
                              'المهام المكتملة: ${weekly['completed']} / ${weekly['total']} • المتأخرة: ${weekly['overdue']}'),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                              value:
                                  (weekly['completionPercent'] as int) / 100),
                          const SizedBox(height: 8),
                          Text(
                              'الالتزام بالمستحق: ${weekly['adherencePercent']}% (${weekly['dueCompleted']} / ${weekly['due']})'),
                          Text(
                              'دقائق مخططة: ${weekly['plannedMinutes']} • محسوبة من المهام المكتملة: ${weekly['completedMinutes']}'),
                          const Divider(),
                          for (final day
                              in (weekly['days'] as List<Map<String, int>>))
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 3),
                                child: Row(children: [
                                  SizedBox(
                                      width: 64,
                                      child: Text(const [
                                        'الإثنين',
                                        'الثلاثاء',
                                        'الأربعاء',
                                        'الخميس',
                                        'الجمعة',
                                        'السبت',
                                        'الأحد'
                                      ][day['weekday']! - 1])),
                                  Expanded(
                                      child: LinearProgressIndicator(
                                          value: day['total'] == 0
                                              ? 0
                                              : day['completed']! /
                                                  day['total']!)),
                                  const SizedBox(width: 8),
                                  Text('${day['completed']}/${day['total']}'),
                                ])),
                          const SizedBox(height: 8),
                          const Text(
                              'يُنسب إنجاز المهمة إلى تاريخها المخطط، وليس تاريخ تنفيذها الفعلي.'),
                        ]))),
          Text('تقرير المسارات والدورات',
              style: Theme.of(context).textTheme.titleLarge),
          AcademySelectField<String>(
            label: 'تصفية حسب المسار أو الدورة',
            icon: Icons.filter_alt_outlined,
            value: selectedPath ?? '',
            options: {
              '': 'جميع المسارات',
              for (final c in cards) c['id'].toString(): c['title'].toString()
            },
            onChanged: (v) => setState(
                () => selectedPath = v == null || v.isEmpty ? null : v),
          ),
          for (final c in cards
              .where((c) => selectedPath == null || c['id'] == selectedPath))
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c['title'].toString(),
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(
                              'مكتمل ${c['completed']} • قيد الدراسة ${c['active']} • متبقٍ ${c['remaining']}'),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                              value: (c['total'] as int) == 0
                                  ? 0
                                  : (c['completed'] as int) /
                                      (c['total'] as int)),
                        ]))),
          if (priorities.isNotEmpty)
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('أولويات الدراسة المقترحة',
                              style: Theme.of(context).textTheme.titleMedium),
                          const Text(
                              'ترتيب مبني على حالة التقدم؛ ليس توصية ذكاء اصطناعي.'),
                          for (final item in priorities)
                            HorizonListRow(
                                dense: true,
                                title: Text(item['title'].toString()),
                                subtitle: Text(
                                    LearningGraph.levels[item['level'] as int]),
                                trailing: TextButton(
                                    onPressed: readOnly
                                        ? null
                                        : () => updateProgress(
                                            item['id'].toString(), 1),
                                    child: const Text('ابدأ'))),
                        ]))),
          const SizedBox(height: 12),
          Text(
              '${nodes.length} عناصر معرفية • ${LearningGraph.levels.length} أنواع',
              style: Theme.of(context).textTheme.titleMedium),
          HorizonPanel(
              padding: EdgeInsets.zero,
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            'تقدم المسارات: ${stats['completed']} مكتمل • ${stats['active']} قيد الدراسة • ${stats['notStarted']} لم يبدأ'),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                            value: stats['total'] == 0
                                ? 0
                                : stats['completed']! / stats['total']!),
                        const SizedBox(height: 8),
                        for (final level in [5, 6, 7])
                          Builder(builder: (context) {
                            final item = LessonProgress.counts(nodes, progress,
                                level: level);
                            return Text(
                                '${LearningGraph.levels[level]}: ${item['completed']} / ${item['total']} مكتمل');
                          }),
                      ]))),
          if (visible.isEmpty)
            const HorizonEmptyState(
                icon: Icons.hub_outlined,
                title: 'لا توجد عناصر بعد',
                body: 'ابدأ بإنشاء قطاع معرفي.'),
          for (final n in visible)
            HorizonListRow(
                leading:
                    CircleAvatar(child: Text('${(n['level'] as int) + 1}')),
                title: Text(n['title'].toString()),
                subtitle: Text(
                    '${LearningGraph.levels[n['level'] as int]}${byId.containsKey(n['parentId']) ? ' ← ${byId[n['parentId']]!['title']}' : ''}\n${n['description'] ?? ''}',
                    maxLines: 3),
                isThreeLine: true,
                onTap: () => edit(n),
                trailing: SizedBox(
                    width: 152,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Expanded(
                          child: AcademySelectField<int>(
                              label: 'التقدم',
                              icon: Icons.insights_outlined,
                              value: progressById[n['id'].toString()] is int
                                  ? progressById[n['id'].toString()] as int
                                  : 0,
                              options: {
                                for (var i = 0;
                                    i < LessonProgress.statuses.length;
                                    i++)
                                  i: LessonProgress.statuses[i]
                              },
                              enabled: !readOnly,
                              onChanged: (v) {
                                if (v != null) {
                                  updateProgress(n['id'].toString(), v);
                                }
                              })),
                      IconButton(
                          onPressed: readOnly ? null : () => delete(n),
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'حذف'),
                    ]))),
          const SizedBox(height: 72),
        ]));
  }
}
