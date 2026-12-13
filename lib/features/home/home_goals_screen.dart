import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'widgets/educational_tools_header.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../core/home/home_goals.dart';
import '../../core/home/home_journey.dart';
import '../../core/home/home_hub.dart';
import '../../core/home/home_focus.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/learning/study_plan.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Goal studio with explainable counters sourced from recorded study events.
class HomeGoalsScreen extends StatefulWidget {
  const HomeGoalsScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<HomeGoalsScreen> createState() => _HomeGoalsScreenState();
}

class _HomeGoalsScreenState extends State<HomeGoalsScreen> {
  List<Map<String, dynamic>> goals = [];
  List<Map<String, dynamic>> tasks = [],
      progress = [],
      focus = [],
      assessments = [],
      journeys = [];
  String? error;
  bool busy = false;
  bool showArchived = false;
  String query = '';
  String metricFilter = 'all';
  String statusFilter = 'all';
  String sortBy = 'due';
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      goals = widget.store.readRecords(HomeGoals.key);
      if (HomeGoals.validate(goals).isNotEmpty) {
        throw const FormatException('invalid goals');
      }
      tasks = widget.store.readRecords(StudyPlan.key);
      progress = widget.store.readRecords(LessonProgress.key);
      focus = widget.store.readRecords(HomeFocus.historyKey);
      assessments = widget.store.readRecords(AssessmentEngine.historyKey);
      journeys = widget.store.readRecords(HomeJourney.key);
      if (StudyPlan.validate(tasks).isNotEmpty ||
          LessonProgress.validate(progress).isNotEmpty ||
          HomeFocus.validateHistory(focus).isNotEmpty ||
          HomeJourney.validate(journeys).isNotEmpty) {
        throw const FormatException('invalid sources');
      }
      error = null;
    } catch (_) {
      error =
          'تعذر قراءة الأهداف أو أحد مصادر القياس. لم تُمسح أي بيانات، وأُوقف التعديل لحمايتها.';
    }
  }

  void _toast(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _save(List<Map<String, dynamic>> next) async {
    if (busy || error != null) return;
    final issues = HomeGoals.validate(next);
    if (issues.isNotEmpty) {
      _toast(issues.first);
      return;
    }
    setState(() => busy = true);
    try {
      await widget.store.writeRecords(HomeGoals.key, next);
      if (mounted) setState(() => goals = next);
    } catch (e) {
      _toast('تعذر حفظ الهدف: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _editGoal(Map<String, dynamic>? original) async {
    final title =
        TextEditingController(text: original?['title']?.toString() ?? '');
    final value =
        TextEditingController(text: original?['target']?.toString() ?? '5');
    String metric = original?['metric']?.toString() ?? 'tasks';
    DateTime start =
        HomeHub.validDate(original?['startDate']) ?? DateTime.now();
    DateTime due = HomeHub.validDate(original?['dueDate']) ??
        DateTime.now().add(const Duration(days: 7));
    try {
      final accept = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, value],
              child: StatefulBuilder(
                  builder: (ctx, update) => EducationalToolsDialog(
                          title: Text(original == null
                              ? 'هدف تعليمي قابل للقياس'
                              : 'تعديل الهدف التعليمي'),
                          content: SizedBox(
                              width: 450,
                              child: SingleChildScrollView(
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                    TextField(
                                        controller: title,
                                        maxLength: 140,
                                        decoration: const InputDecoration(
                                            labelText: 'عنوان الهدف')),
                                    const SizedBox(height: 8),
                                    AcademySelectField<String>(
                                        label: 'ما الذي سنقيسه؟',
                                        icon: Icons.insights_rounded,
                                        value: metric,
                                        options: HomeGoals.metrics,
                                        onChanged: (v) {
                                          if (v != null) {
                                            update(() => metric = v);
                                          }
                                        }),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: value,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            labelText: 'القيمة المستهدفة')),
                                    ListTile(
                                        title: const Text('بداية القياس'),
                                        subtitle: Text(HomeHub.day(start)),
                                        trailing: const Icon(Icons.event),
                                        onTap: () async {
                                          final d = await horizonShowDatePicker(
                                              context: ctx,
                                              initialDate: start,
                                              firstDate: DateTime(2020),
                                              lastDate: DateTime(2100));
                                          if (d != null) {
                                            update(() => start = d);
                                          }
                                        }),
                                    HorizonListRow(
                                        title: const Text('موعد انتهاء الهدف'),
                                        subtitle: Text(HomeHub.day(due)),
                                        trailing:
                                            const Icon(Icons.event_available),
                                        onTap: () async {
                                          final d = await horizonShowDatePicker(
                                              context: ctx,
                                              initialDate: due,
                                              firstDate: DateTime(2020),
                                              lastDate: DateTime(2100));
                                          if (d != null) update(() => due = d);
                                        }),
                                    const Text(
                                        'يُحسب التقدم من الأحداث المسجلة بتواريخها. بيانات الماضي بلا تاريخ إنجاز لا تُحتسب.',
                                        style: TextStyle(fontSize: 12)),
                                  ]))),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('إلغاء')),
                            FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text(original == null
                                    ? 'إنشاء'
                                    : 'حفظ التعديلات'))
                          ]))));
      if (accept != true || !mounted) return;
      if (due.isBefore(start)) {
        _toast('موعد النهاية يجب ألا يسبق تاريخ البداية');
        return;
      }
      final target = int.tryParse(value.text.trim());
      if (target == null || target <= 0) {
        _toast('أدخل قيمة مستهدفة صحيحة أكبر من صفر');
        return;
      }
      final next = original == null
          ? HomeGoals.add(goals,
              id: 'goal_${DateTime.now().microsecondsSinceEpoch}',
              title: title.text,
              metric: metric,
              target: target,
              start: start,
              due: due)
          : HomeGoals.update(goals, original['id'].toString(),
              title: title.text,
              metric: metric,
              target: target,
              start: start,
              due: due);
      await _save(next);
    } catch (e) {
      _toast('لم يُنشأ الهدف: ${describeError(e)}');
    } finally {
      title.dispose();
      value.dispose();
    }
  }

  Future<void> _deleteGoal(Map<String, dynamic> goal) async {
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => EducationalToolsDialog(
                title: const Text('حذف الهدف؟'),
                content: Text(
                    'سيُحذف «${goal['title']}» من الأهداف فقط، دون حذف مهامك أو سجل تعلمك.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد الحذف'))
                ]));
    if (confirmed == true && mounted) {
      await _save(HomeGoals.delete(goals, goal['id'].toString()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final measured = <String, Map<String, dynamic>>{};
    if (error == null) {
      for (final goal in goals) {
        measured[goal['id'].toString()] = HomeGoals.measure(goal,
            tasks: tasks,
            progress: progress,
            focus: focus,
            assessments: assessments,
            journeys: journeys,
            now: now);
      }
    }
    bool matchesStatus(Map<String, dynamic> goal) {
      if (statusFilter == 'all') return true;
      if (statusFilter == 'archived') return goal['archived'] == true;
      if (goal['archived'] == true) return false;
      final stats = measured[goal['id'].toString()];
      if (statusFilter == 'complete') return stats?['complete'] == true;
      if (statusFilter == 'overdue') return stats?['overdue'] == true;
      if (statusFilter == 'risk') return stats?['atRisk'] == true;
      return stats?['complete'] != true && stats?['overdue'] != true;
    }

    final visible = goals
        .where((r) =>
            (showArchived ||
                statusFilter == 'archived' ||
                r['archived'] != true) &&
            matchesStatus(r) &&
            (metricFilter == 'all' || r['metric'] == metricFilter) &&
            (query.isEmpty ||
                r['title']
                    .toString()
                    .toLowerCase()
                    .contains(query.toLowerCase())))
        .toList();
    visible.sort((a, b) {
      if (sortBy == 'progress') {
        final ar = measured[a['id'].toString()]?['ratio'] as double? ?? 0;
        final br = measured[b['id'].toString()]?['ratio'] as double? ?? 0;
        return br.compareTo(ar);
      }
      if (sortBy == 'title') {
        return a['title'].toString().compareTo(b['title'].toString());
      }
      return a['dueDate'].toString().compareTo(b['dueDate'].toString());
    });
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('استوديو الأهداف التعليمية'),
            actions: [
              IconButton(
                  tooltip: 'تحديث',
                  onPressed: () => setState(_load),
                  icon: const Icon(Icons.refresh))
            ]),
        floatingActionButton: autoHideFab(error != null
            ? null
            : FloatingActionButton.extended(
                onPressed: busy ? null : () => _editGoal(null),
                icon: const Icon(Icons.add),
                label: const Text('هدف جديد'))),
        body: HorizonListView.children(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
            children: [
              EducationalToolsHeader(
                  title: 'أهدافي التعليمية',
                  description:
                      'أهداف قابلة للقياس من سجلات الدراسة الحقيقية؛ لا تُحتسب أنشطة غير موثقة.',
                  icon: Icons.flag_outlined,
                  countLabel:
                      'عدد الأهداف: ${goals.length} • المعروضة: ${visible.length}'),
              if (error != null)
                EducationalToolsFeedback(message: error!, isError: true),
              EducationalToolsSection(
                  title: 'البحث والتصفية',
                  icon: Icons.tune_rounded,
                  child: Column(children: [
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        onChanged: (v) => setState(() => query = v.trim()),
                        decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search_rounded),
                            labelText: 'البحث في الأهداف',
                            border: OutlineInputBorder())),
                    const SizedBox(height: 10),
                    AcademySelectField<String>(
                        label: 'تصفية حسب مقياس الهدف',
                        icon: Icons.filter_list_rounded,
                        value: metricFilter,
                        options: {'all': 'جميع المقاييس', ...HomeGoals.metrics},
                        onChanged: (v) {
                          if (v != null) setState(() => metricFilter = v);
                        }),
                    const SizedBox(height: 10),
                    AcademySelectField<String>(
                        label: 'حالة الهدف',
                        icon: Icons.tune_rounded,
                        value: statusFilter,
                        options: const {
                          'all': 'كل الحالات',
                          'active': 'قيد التنفيذ',
                          'complete': 'مكتملة',
                          'risk': 'معرضة للتأخر',
                          'overdue': 'متأخرة',
                          'archived': 'مؤرشفة'
                        },
                        onChanged: (v) {
                          if (v != null) setState(() => statusFilter = v);
                        }),
                    const SizedBox(height: 10),
                    AcademySelectField<String>(
                        label: 'ترتيب الأهداف',
                        icon: Icons.sort_rounded,
                        value: sortBy,
                        options: const {
                          'due': 'الأقرب موعدًا',
                          'progress': 'الأعلى إنجازًا',
                          'title': 'حسب العنوان'
                        },
                        onChanged: (v) {
                          if (v != null) setState(() => sortBy = v);
                        }),
                  ])),
              HorizonPanel(
                  child: Wrap(spacing: 14, runSpacing: 8, children: [
                Text('الإجمالي: ${goals.length}'),
                Text(
                    'النشطة: ${goals.where((g) => g['archived'] != true).length}'),
                Text(
                    'المؤرشفة: ${goals.where((g) => g['archived'] == true).length}'),
              ])),
              SwitchListTile(
                  title: const Text('إظهار الأهداف المؤرشفة'),
                  value: showArchived,
                  onChanged: (v) => setState(() => showArchived = v)),
              if (error == null && visible.isEmpty)
                EducationalToolsEmptyState(
                    icon: Icons.info_outline,
                    title: goals.isEmpty
                        ? 'لا توجد أهداف بعد'
                        : 'لا توجد نتائج مطابقة',
                    message: goals.isEmpty
                        ? 'ابدأ بهدف أسبوعي واقعي ثم راقب النتائج الموثقة.'
                        : 'غيّر البحث أو عوامل التصفية لعرض أهداف أخرى.'),
              if (error == null)
                for (final goal in visible)
                  Builder(builder: (context) {
                    final stats = measured[goal['id'].toString()]!;
                    final accent = stats['complete'] == true
                        ? Colors.green
                        : stats['atRisk'] == true
                            ? Colors.orange
                            : Theme.of(context).colorScheme.primary;
                    return EducationalToolsCard(
                        padding: EdgeInsets.zero,
                        child: Padding(
                            padding: const EdgeInsets.all(15),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Expanded(
                                        child: Text(goal['title'].toString(),
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.bold))),
                                    Icon(
                                        stats['complete'] == true
                                            ? Icons.verified
                                            : Icons.flag_outlined,
                                        color: accent)
                                  ]),
                                  const SizedBox(height: 7),
                                  Text(
                                      '${HomeGoals.metrics[goal['metric']]}: ${stats['current']} / ${stats['target']}'),
                                  const SizedBox(height: 8),
                                  LinearProgressIndicator(
                                      value: stats['ratio'] as double,
                                      minHeight: 8),
                                  const SizedBox(height: 8),
                                  Text(
                                      'المتبقي ${stats['remaining']} • الأيام المتبقية ${stats['daysLeft']} • حتى ${goal['dueDate']}'),
                                  if (stats['overdue'] == true)
                                    Text('تجاوز الهدف موعده دون اكتمال.',
                                        style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error)),
                                  if (stats['atRisk'] == true)
                                    const Text(
                                        'تنبيه إرشادي: الوتيرة المسجلة قد لا تكفي للموعد.',
                                        style: TextStyle(color: Colors.orange)),
                                  if (stats['projected'] != null)
                                    Text(
                                        'تقدير خطي أولي للفترة: ${stats['projected']} — ليس توقعاً مؤكداً.'),
                                  EducationalToolsActions(children: [
                                    TextButton.icon(
                                        onPressed:
                                            busy ? null : () => _editGoal(goal),
                                        icon: const Icon(Icons.edit_outlined),
                                        label: const Text('تعديل')),
                                    TextButton.icon(
                                        onPressed: busy
                                            ? null
                                            : () => _deleteGoal(goal),
                                        icon: const Icon(Icons.delete_outline),
                                        label: const Text('حذف')),
                                  ]),
                                  Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: TextButton.icon(
                                          onPressed: busy
                                              ? null
                                              : () => _save(HomeGoals.archive(
                                                  goals,
                                                  goal['id'].toString(),
                                                  goal['archived'] != true)),
                                          icon: Icon(goal['archived'] == true
                                              ? Icons.unarchive_outlined
                                              : Icons.archive_outlined),
                                          label: Text(goal['archived'] == true
                                              ? 'إعادة التنشيط'
                                              : 'أرشفة'))),
                                ])));
                  }),
            ]));
  }
}
