import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../core/home/home_progress_coordinator.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/learning/progress_tracking.dart';
import '../../core/learning/progress_tracking_insights.dart';
import '../../core/learning/progress_tracking_comparisons.dart';
import '../../core/learning/progress_enterprise_analytics.dart';
import '../../core/learning/progress_integrity_audit.dart';
import '../../core/learning/study_plan.dart';
import '../../core/storage/local_store.dart';
import '../assessments/track_picker.dart';

class ProgressTrackingScreen extends StatefulWidget {
  const ProgressTrackingScreen({super.key, required this.store});

  final LocalStore store;

  @override
  State<ProgressTrackingScreen> createState() => _ProgressTrackingScreenState();
}

class _ProgressTrackingScreenState extends State<ProgressTrackingScreen> {
  int _revision = 0;
  int _insightDays = 30;
  DateTime? _customStart;
  DateTime? _customEnd;
  int _comparisonLevel = 2;
  int _insightBuckets = 8;
  int? _selectedBucket;
  String fTrack = 'all';
  String fSubject = 'all';
  String fStatus = 'all';
  String fUnit = 'all';
  int fDays = 0;
  static const _statusLabels = {
    'all': 'كل الحالات',
    'notStarted': 'لم تبدأ',
    'active': 'قيد الدراسة',
    'done': 'مكتملة'
  };
  static const _periodLabels = {
    0: 'كل الفترات',
    7: 'آخر 7 أيام',
    30: 'آخر 30 يوماً'
  };

  static String _stamp(String? iso) {
    final at = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (at == null) return 'وقت غير معروف';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final date = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100));
    if (date == null || !mounted) return null;
    final time = await horizonShowTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _chooseWindow(bool beginning, DateTime current) async {
    final selected = await _pickDateTime(current);
    if (selected == null || !mounted) return;
    setState(() {
      if (beginning) {
        _customStart = selected;
      } else {
        _customEnd = selected;
      }
      _selectedBucket = null;
    });
  }

  Future<void> _exportComparisons(
      DateTime start, DateTime end, List<Map<String, dynamic>> groups) async {
    try {
      final csv = ProgressTrackingComparisons.csv(
          start: start,
          end: end,
          groups: groups,
          dimension: _comparisonLevel.toString());
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير مقارنات متابعة التقدم',
          fileName: 'progress_comparisons.csv',
          bytes: Uint8List.fromList(utf8.encode(csv)),
          type: FileType.custom,
          allowedExtensions: ['csv']);
      if (path != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حفظ تقرير المقارنات')));
      }
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _exportEnterprise(
      DateTime start, DateTime end, Map<String, dynamic> report) async {
    try {
      final csv = ProgressEnterpriseAnalytics.csv(
          result: report, start: start, end: end);
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'تقرير متابعة التقدم المؤسسي',
          fileName: 'progress_enterprise_report.csv',
          bytes: Uint8List.fromList(utf8.encode(csv)),
          type: FileType.custom,
          allowedExtensions: ['csv']);
      if (path != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حفظ التقرير المؤسسي')));
      }
    } catch (error) {
      _showError(error);
    }
  }

  void _reload() => setState(() => _revision++);

  void _showError(Object error) {
    if (!mounted) return;
    final message = error is StateError
        ? error.message.toString()
        : error is FormatException
            ? error.message
            : 'تعذر الحفظ';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _savePosition(String lessonId, int percent) async {
    try {
      await HomeProgressCoordinator.commitPosition(
          store: widget.store, lessonId: lessonId, percent: percent);
      _reload();
    } catch (error) {
      _showError(error);
      _reload();
    }
  }

  Future<void> _saveWeight(int percent) async {
    try {
      await widget.store.writeRecords(ProgressTracking.weightKey,
          ProgressTracking.setLessonSharePercent(percent));
      _reload();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _saveRule(
      {required bool requirePosition, required int minPosition}) async {
    try {
      await widget.store.writeRecords(
          ProgressTracking.ruleKey,
          ProgressTracking.setCompletionRule(
              requirePosition: requirePosition, minPosition: minPosition));
      _reload();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _assignAssessmentTrack(
      String source, String id, String trackId) async {
    try {
      final key = source == 'objective'
          ? ObjectiveQuiz.attemptsKey
          : AssessmentEngine.historyKey;
      final raw = widget.store.read(key);
      final records = widget.store.readRecords(key);
      final nodes = widget.store.readRecords(LearningGraph.key);
      final next =
          ProgressTracking.setAssessmentTrack(records, id, trackId, nodes);
      await widget.store
          .writeRecordsBatch({key: next}, expectedRaw: {key: raw});
      _reload();
    } catch (error) {
      _showError(error);
      _reload();
    }
  }

  Future<void> _savePrerequisites(
      String lessonId, List<String> requiredIds) async {
    try {
      final raw = widget.store.read(LearningGraph.key);
      final nodes = widget.store.readRecords(LearningGraph.key);
      final next =
          ProgressTracking.setPrerequisites(nodes, lessonId, requiredIds);
      final issues = LearningGraph.validate(next);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      await widget.store.writeRecordsBatch({LearningGraph.key: next},
          expectedRaw: {LearningGraph.key: raw});
      _reload();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _editPrerequisites(BuildContext context,
      Map<String, dynamic> lesson, List<Map<String, dynamic>> nodes) async {
    final lessonId = lesson['id']?.toString() ?? '';
    final lessons = nodes
        .where((n) => n['level'] == 5 && n['id']?.toString() != lessonId)
        .toList();
    final current = Set<String>.from(
        LearningGraph.prerequisiteMap(nodes)[lessonId] ?? const <String>[]);
    final selected = Set<String>.from(current);
    final result = await horizonShowDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (_, setDialog) {
        final prereqs = LearningGraph.prerequisiteMap(nodes);
        return AlertDialog(
          title: Text('متطلبات: ${lesson['title'] ?? 'درس'}'),
          content: SizedBox(
            width: double.maxFinite,
            child: HorizonListView.children(shrinkWrap: true, children: [
              if (lessons.isEmpty)
                const HorizonInlineEmpty('لا توجد دروس أخرى لاختيارها كمتطلب.'),
              for (final candidate in lessons)
                Builder(builder: (_) {
                  final id = candidate['id']?.toString() ?? '';
                  // A lesson that already depends on this one cannot become its prerequisite.
                  final trial = {...prereqs, lessonId: selected.toList()};
                  final wouldCycle =
                      LearningGraph.reachesPrerequisite(trial, id, lessonId);
                  return CheckboxListTile(
                    value: selected.contains(id),
                    title: Text(candidate['title']?.toString() ?? 'عنصر دراسي'),
                    subtitle: wouldCycle && !selected.contains(id)
                        ? const Text(
                            'يسبب تكرارًا دائريًا مع متطلبات هذا الدرس')
                        : null,
                    onChanged: wouldCycle && !selected.contains(id)
                        ? null
                        : (v) => setDialog(() =>
                            v == true ? selected.add(id) : selected.remove(id)),
                  );
                }),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, selected),
                child: const Text('حفظ')),
          ],
        );
      }),
    );
    if (result == null) return;
    await _savePrerequisites(lessonId, result.toList());
  }

  void _openPrerequisiteEditor(BuildContext context) {
    final nodes = widget.store.readRecords(LearningGraph.key);
    final lessons = nodes.where((n) => n['level'] == 5).toList();
    horizonShowBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: HorizonListView.children(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text('اختر درساً لتحرير متطلباته السابقة',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (lessons.isEmpty)
                const HorizonInlineEmpty('لا توجد دروس في مخطط التعلم.'),
              for (final lesson in lessons)
                ListTile(
                  leading: const Icon(Icons.account_tree_outlined),
                  title: Text(lesson['title']?.toString() ?? 'عنصر دراسي'),
                  subtitle: Text(
                      'متطلبات: ${(LearningGraph.prerequisiteMap(nodes)[lesson['id']?.toString() ?? ''] ?? const []).length}'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _editPrerequisites(context, lesson, nodes);
                  },
                ),
            ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nodes = widget.store.readRecords(LearningGraph.key);
    final progress = widget.store.readRecords(LessonProgress.key);
    final history = widget.store.readRecords(AssessmentEngine.historyKey);
    final attempts = widget.store.readRecords(ObjectiveQuiz.attemptsKey);
    final assessments = [...history, ...attempts];
    final unlinked = ProgressTracking.unlinkedAssessments(history, attempts);
    final lessonPct = ProgressTracking.lessonSharePercent(
        widget.store.readRecords(ProgressTracking.weightKey));
    final assessPct = 100 - lessonPct;
    final rule = ProgressTracking.completionRule(
        widget.store.readRecords(ProgressTracking.ruleKey));
    final requirePosition = rule['requirePosition'] as bool;
    final minPosition = rule['minPosition'] as int;
    final summaries = ProgressTracking.summaries(nodes, progress,
        assessments: assessments,
        lessonShare: lessonPct / 100,
        requirePosition: requirePosition,
        minPosition: minPosition);
    final units = <String>{
      for (final n in nodes)
        if (n['level'] == 4 && (n['title']?.toString() ?? '').trim().isNotEmpty)
          n['title'].toString()
    }.toList();
    final subjects = [
      for (final n in nodes)
        if (n['level'] == 1 && (n['title']?.toString() ?? '').trim().isNotEmpty)
          n['title'].toString()
    ];
    final lessonRows = ProgressTracking.lessonRows(nodes, progress,
        track: fTrack,
        subject: fSubject,
        unit: fUnit,
        status: fStatus,
        days: fDays,
        now: DateTime.now());
    final evidence = ProgressTracking.evidence(nodes, progress);
    final unassigned = ProgressTracking.unassigned(nodes, progress);
    final lockedRows = ProgressTracking.locked(nodes, progress);
    final inProgress = ProgressTracking.inProgress(nodes, progress);
    final hasLessons = nodes.any((n) => n['level'] == 5);
    final insightEnd = _customEnd ?? DateTime.now();
    final insightStart =
        _customStart ?? insightEnd.subtract(Duration(days: _insightDays));
    final validWindow = !insightEnd.isBefore(insightStart);
    final comparisonGroups = ProgressTrackingComparisons.byGroup(
        nodes: nodes, progress: progress, level: _comparisonLevel);
    final insight = validWindow
        ? ProgressTrackingInsights.analyze(
            nodes: nodes,
            progress: progress,
            start: insightStart,
            end: insightEnd,
            buckets: _insightBuckets)
        : <String, dynamic>{
            'total': 0,
            'done': 0,
            'active': 0,
            'notStarted': 0,
            'percent': null,
            'verifiedCompletions': 0,
            'events': List<int>.filled(_insightBuckets, 0),
            'duplicateRecords': 0,
            'orphanRecords': 0,
            'invalidTimestamps': 0,
            'missingTimestamps': 0,
            'recent': <Map<String, dynamic>>[],
          };
    final integrity =
        ProgressIntegrityAudit.inspect(nodes: nodes, progress: progress);
    final enterprise = validWindow
        ? ProgressEnterpriseAnalytics.analyze(
            nodes: nodes,
            progress: progress,
            plan: widget.store.readRecords(StudyPlan.key),
            start: insightStart,
            end: insightEnd)
        : null;
    final insightEvents = insight['events'] as List<int>;
    final maxEvents = insightEvents.fold<int>(1, (a, b) => b > a ? b : a);

    return Scaffold(
      appBar: AcademyAppBar(title: const Text('متابعة التقدم')),
      body: HorizonListView.children(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            const HorizonSectionHeader(
                title: 'مركز متابعة التقدم والتحقق',
                icon: Icons.insights_outlined,
                subtitle: 'إنجاز الدروس وأدلة الإنجاز المؤرخة وجودة السجلات'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Text(
                      'الدروس: ${insight['total']} • مكتملة: ${insight['done']} • قيد الدراسة: ${insight['active']} • لم تبدأ: ${insight['notStarted']}'),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                      value: insight['percent'] == null
                          ? 0
                          : (insight['percent'] as int) / 100),
                  Text(insight['percent'] == null
                      ? 'لا توجد دروس لقياس التقدم'
                      : 'الإنجاز الإجمالي: ${insight['percent']}٪'),
                  const SizedBox(height: 10),
                  Wrap(spacing: 12, children: [
                    AcademyDropdown<int>(
                        value: _insightDays,
                        items: const [7, 30, 90, 365]
                            .map((v) => DropdownMenuItem(
                                value: v, child: Text('آخر $v يوم')))
                            .toList(),
                        onChanged: (v) => setState(() {
                              if (v != null) _insightDays = v;
                              _selectedBucket = null;
                            })),
                    AcademyDropdown<int>(
                        value: _insightBuckets,
                        items: const [4, 8, 12, 24]
                            .map((v) => DropdownMenuItem(
                                value: v, child: Text('$v شرائح')))
                            .toList(),
                        onChanged: (v) => setState(() {
                              if (v != null) _insightBuckets = v;
                              _selectedBucket = null;
                            })),
                  ]),
                  const Divider(),
                  Text(
                      'الفترة الدقيقة: ${_stamp(insightStart.toIso8601String())} ← ${_stamp(insightEnd.toIso8601String())}'),
                  HorizonFlow(spacing: 8, runSpacing: 4, children: [
                    OutlinedButton.icon(
                        onPressed: () => _chooseWindow(true, insightStart),
                        icon: const Icon(Icons.event),
                        label: const Text('تحديد البداية: تاريخ ووقت')),
                    OutlinedButton.icon(
                        onPressed: () => _chooseWindow(false, insightEnd),
                        icon: const Icon(Icons.event_available),
                        label: const Text('تحديد النهاية: تاريخ ووقت')),
                    TextButton(
                        onPressed: () => setState(() {
                              _customStart = null;
                              _customEnd = null;
                              _selectedBucket = null;
                            }),
                        child: const Text('إلغاء التخصيص')),
                  ]),
                  if (!validWindow)
                    Text('خطأ: نهاية الفترة تسبق بدايتها. عدّل التاريخ والوقت.',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  const Text(
                      'الإنجازات المؤرخة داخل الفترة (اضغط على عمود لعرض تفاصيله)'),
                  SizedBox(
                      height: 120,
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < insightEvents.length; i++)
                              Expanded(
                                  child: Semantics(
                                      button: true,
                                      label:
                                          'الشريحة ${i + 1}: ${insightEvents[i]} إنجاز',
                                      child: InkWell(
                                          onTap: () => setState(
                                              () => _selectedBucket = i),
                                          child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 2),
                                              child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.end,
                                                  children: [
                                                    Text('${insightEvents[i]}',
                                                        style: theme.textTheme
                                                            .labelSmall),
                                                    Container(
                                                        height: 8 +
                                                            80 *
                                                                insightEvents[
                                                                    i] /
                                                                maxEvents,
                                                        decoration: BoxDecoration(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        5),
                                                            color: _selectedBucket ==
                                                                    i
                                                                ? theme
                                                                    .colorScheme
                                                                    .tertiary
                                                                : theme
                                                                    .colorScheme
                                                                    .primary)),
                                                  ]))))),
                          ])),
                  if (_selectedBucket != null &&
                      _selectedBucket! < insightEvents.length)
                    Text(
                        'الشريحة ${_selectedBucket! + 1} من $_insightBuckets: ${insightEvents[_selectedBucket!]} إنجاز موثق بوقت داخل الفترة.'),
                  const SizedBox(height: 8),
                  Text(
                      'أدلة الإنجاز المؤرخة: ${insight['verifiedCompletions']} • سجلات بلا درس: ${insight['orphanRecords']} • معرّفات مكررة: ${insight['duplicateRecords']}'),
                  Text(
                      'أوقات إنجاز مفقودة: ${insight['missingTimestamps']} • غير صالحة: ${insight['invalidTimestamps']}'),
                  if ((insight['recent'] as List).isNotEmpty) ...[
                    const Divider(),
                    Text('أحدث الإنجازات ضمن الفترة',
                        style: theme.textTheme.titleSmall),
                    for (final e in (insight['recent'] as List).take(8))
                      Text('• ${e['title']} — ${_stamp(e['at']?.toString())}'),
                  ],
                ])),
            const HorizonSectionHeader(
                title: 'مقارنة التقدم بين المجموعات',
                icon: Icons.compare_arrows_outlined,
                subtitle:
                    'مقارنة نسب الدروس المكتملة حسب المادة أو المسار أو الوحدة'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  AcademyDropdown<int>(
                      value: _comparisonLevel,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('حسب المادة')),
                        DropdownMenuItem(value: 2, child: Text('حسب المسار')),
                        DropdownMenuItem(value: 4, child: Text('حسب الوحدة')),
                      ],
                      onChanged: (v) => setState(() {
                            if (v != null) _comparisonLevel = v;
                          })),
                  if (comparisonGroups.isEmpty)
                    const HorizonInlineEmpty('لا توجد مجموعات قابلة للمقارنة'),
                  for (final row in comparisonGroups) ...[
                    Text(
                        '${row['name']} • ${row['done']}/${row['total']} مكتمل • ${row['percent']}٪'),
                    LinearProgressIndicator(
                        value: (row['percent'] as int) / 100),
                    const SizedBox(height: 10),
                  ],
                  OutlinedButton.icon(
                      onPressed: validWindow
                          ? () => _exportComparisons(
                              insightStart, insightEnd, comparisonGroups)
                          : null,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تصدير مقارنات التقدم CSV')),
                  const Text(
                      'المقارنات تعرض الحالة الحالية للدروس؛ لا تمثل تاريخًا سابقًا ولا تتغير بتغيير فترة الأحداث.'),
                ])),
            const HorizonSectionHeader(
                title: 'المركز المؤسسي للتقدم والخطط والتاريخ',
                icon: Icons.account_tree_outlined,
                subtitle:
                    'المناهج والدورات والوحدات • الخطة مقابل الإنجاز • الانتقالات المسجلة • جودة الأدلة'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const Text('تدقيق سلامة التقدم',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                      'السجلات: ${integrity['totalProgress']} • العناصر المتأثرة: ${integrity['affectedCount']}'),
                  Text(
                      'السجلات اليتيمة: ${integrity['orphanProgress']} • التكرارات: ${integrity['duplicateProgress']} • الأحداث المكررة: ${integrity['duplicateEvents']}'),
                  Text(
                      'انقطاع تسلسل الأحداث: ${integrity['brokenChain']} • أحداث مستقبلية: ${integrity['futureEvents']} • أحداث غير صالحة: ${integrity['invalidHistory']}'),
                  if ((integrity['affectedIds'] as List).isNotEmpty)
                    Text(
                        'المعرفات المتأثرة (حتى 100): ${(integrity['affectedIds'] as List).join('، ')}'),
                  if (integrity['truncated'] == true)
                    const Text(
                        'هناك عناصر إضافية لم تُعرض؛ استخدم تدقيق البيانات الكامل.'),
                ])),
            if (enterprise != null)
              HorizonPanel(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    Text(
                        'الخطة ضمن الفترة: ${enterprise['plannedDone']} من ${enterprise['planned']} مكتمل'
                        ' • نسبة الالتزام: ${enterprise['plannedPercent'] == null ? 'غير متاحة' : '${enterprise['plannedPercent']}٪'}'),
                    Text(
                        'المهام المتأخرة: ${enterprise['overdue']} • المستحقة غير المكتملة: ${enterprise['dueIncomplete']}'),
                    Text(
                        'انتقالات الحالات المؤرخة: ${enterprise['transitions']} • تراجعات مسجلة: ${enterprise['regressions']}'),
                    const Divider(),
                    Text('مقارنة هرم المناهج (المسارات / الدورات / الوحدات)',
                        style: theme.textTheme.titleSmall),
                    if ((enterprise['groups'] as List).isEmpty)
                      const HorizonInlineEmpty(
                          'لا توجد علاقات منهجية صالحة للمقارنة.'),
                    for (final group
                        in (enterprise['groups'] as List).take(24)) ...[
                      Text(
                          '${group['name']} • ${group['done']}/${group['total']} • ${group['percent']}٪'),
                      LinearProgressIndicator(
                          value: (group['percent'] as int) / 100),
                      const SizedBox(height: 7),
                    ],
                    const Divider(),
                    Text('مهام تحتاج تدخلًا مع دليل الخطة',
                        style: theme.textTheme.titleSmall),
                    if ((enterprise['actionable'] as List).isEmpty)
                      const HorizonInlineEmpty(
                          'لا توجد مهام مستحقة غير منجزة ضمن الفترة.'),
                    for (final task
                        in (enterprise['actionable'] as List).take(12))
                      Text(
                          '• ${task['title']} — ${task['date']} — ${task['reason'] == 'overdue' ? 'متأخرة' : 'مستحقة اليوم'} — مرجع: ${task['evidence']}'),
                    const Divider(),
                    Text('آخر انتقالات حالة الدروس المسجلة',
                        style: theme.textTheme.titleSmall),
                    if ((enterprise['history'] as List).isEmpty)
                      const HorizonInlineEmpty(
                          'لا توجد انتقالات محفوظة في الفترة. لا يمكن استنتاج تاريخ سابق من الحالة الحالية.'),
                    for (final item in (enterprise['history'] as List).take(8))
                      Text(
                          '${item['id']}: ${item['from']} ← ${item['to']} • ${_stamp(item['at']?.toString())}'),
                    const Divider(),
                    Text('جودة البيانات', style: theme.textTheme.titleSmall),
                    for (final issue in (enterprise['quality'] as Map).entries)
                      Text('${issue.key}: ${issue.value}'),
                    const Divider(),
                    Text('توصيات مبنية على الأدلة',
                        style: theme.textTheme.titleSmall),
                    for (final advice
                        in (enterprise['recommendations'] as List))
                      Text('• $advice'),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                        onPressed: () => _exportEnterprise(
                            insightStart, insightEnd, enterprise),
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('تصدير التقرير المؤسسي الموحد CSV')),
                    const Text(
                        'نسبة الخطة تحسب المهام المؤرخة المحفوظة؛ ولا تساوي نسبة إكمال الدروس. '
                        'تسجيل الانتقالات يبدأ من تغييرات الحالات الجديدة فقط، دون إنشاء تاريخ بأثر رجعي.'),
                  ])),
            HorizonNotice(
                icon: Icons.info_outline,
                title: 'كيف تُحسب النسبة؟',
                body:
                    'نسبة المسار = $lessonPct٪ من الدروس المكتملة + $assessPct٪ من متوسط التقييمات المرتبطة بالمسار. '
                    'إن لم تُرتبط تقييمات بالمسار فالنسبة من الدروس وحدها. إكمال النشاط أو تغيير موضعك داخل الدرس لا يغيّر النسبة. '
                    'موضعك داخل الدرس يُحفظ للدروس قيد الدراسة فقط كنسبة من 0 إلى 100. '
                    'المتطلبات السابقة تُحفظ في مخطط التعلم نفسه، والدرس المكتمل لا يُقفل.'),
            if (unassigned > 0)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: HorizonNotice(
                      icon: Icons.label_off_outlined,
                      title: 'دروس بلا مسار',
                      body:
                          'يوجد $unassigned درس مسجل حالته ولا يتبع أي مسار في مخطط التعلم، ولا يدخل في النسب.')),
            const HorizonSectionHeader(
                title: 'المسارات',
                icon: Icons.route_outlined,
                subtitle: 'نسبة كل مسار من دروسه المكتملة'),
            Text(
                'وزن الدروس في نسبة المسار: $lessonPct٪ • التقييمات: $assessPct٪'),
            Slider(
                value: lessonPct.toDouble(),
                min: 50,
                max: 100,
                divisions: 5,
                label: '$lessonPct٪',
                onChanged: (v) => _saveWeight(v.round())),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('شرط موضع التوقف لإكمال الدرس'),
                subtitle: Text(
                    'يُحتسب الدرس مكتملاً في النسبة إذا بلغ موضعه قبل الإكمال $minPosition٪ أو أكثر'),
                value: requirePosition,
                onChanged: (v) =>
                    _saveRule(requirePosition: v, minPosition: minPosition)),
            if (requirePosition)
              Slider(
                  value: minPosition.toDouble(),
                  min: 50,
                  max: 100,
                  divisions: 5,
                  label: '$minPosition٪',
                  onChanged: (v) =>
                      _saveRule(requirePosition: true, minPosition: v.round())),
            if (summaries.isEmpty)
              const HorizonEmptyState(
                  icon: Icons.route_outlined,
                  title: 'لا توجد مسارات في مخطط التعلم',
                  body: 'أضف مسارات في مخطط التعلم لتظهر نسبها هنا.')
            else
              ...summaries.map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonPanel(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        Text(s['track'] as String,
                            style: theme.textTheme.titleMedium),
                        if ((s['locked'] as int) > 0)
                          Text('مقفل بمتطلبات غير مستوفاة: ${s['locked']}',
                              style: theme.textTheme.labelLarge),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                            value: (s['total'] as int) == 0
                                ? 0
                                : (s['done'] as int) / (s['total'] as int)),
                        const SizedBox(height: 6),
                        Text(
                            '${s['done']} من ${s['total']} دروس مكتملة • ${s['percent']}%'),
                        Text(
                            s['assessmentPercent'] == null
                                ? 'الدروس ${s['lessonPercent']}٪ • لا توجد تقييمات مرتبطة بهذا المسار'
                                : 'الدروس ${s['lessonPercent']}٪ • التقييمات ${s['assessmentPercent']}٪ • الكلية ${s['percent']}٪',
                            style: theme.textTheme.bodySmall),
                        const SizedBox(height: 6),
                        Text(
                            s['lastInProgress'] == null
                                ? 'لا يوجد درس قيد الدراسة في هذا المسار.'
                                : 'آخر درس قيد الدراسة: ${s['lastInProgress']} (آخر تحديث: ${_stamp(s['lastAt'] as String?)})',
                            style: theme.textTheme.bodyMedium),
                      ])))),
            const HorizonSectionHeader(
                title: 'كل الدروس',
                icon: Icons.menu_book_outlined,
                subtitle: 'صفِّ الدروس حسب المسار والمادة والحالة والفترة'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final name in ['all', ...ProgressTracking.tracks(nodes)])
                ChoiceChip(
                    label: Text(name == 'all' ? 'كل المسارات' : name),
                    selected: fTrack == name,
                    onSelected: (_) => setState(() => fTrack = name)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final name in ['all', ...subjects])
                ChoiceChip(
                    label: Text(name == 'all' ? 'كل المواد' : name),
                    selected: fSubject == name,
                    onSelected: (_) => setState(() => fSubject = name)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final name in ['all', ...units])
                ChoiceChip(
                    label: Text(name == 'all' ? 'كل الوحدات' : name),
                    selected: fUnit == name,
                    onSelected: (_) => setState(() => fUnit = name)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in _statusLabels.entries)
                ChoiceChip(
                    label: Text(e.value),
                    selected: fStatus == e.key,
                    onSelected: (_) => setState(() => fStatus = e.key)),
              for (final e in _periodLabels.entries)
                ChoiceChip(
                    label: Text(e.value),
                    selected: fDays == e.key,
                    onSelected: (_) => setState(() => fDays = e.key)),
            ]),
            const SizedBox(height: 8),
            if (lessonRows.isEmpty)
              const HorizonEmptyState(
                  icon: Icons.filter_alt_off_outlined,
                  title: 'لا دروس تطابق الفلاتر')
            else
              ...lessonRows.map((r) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonListRow(
                      leading: Icon(r['status'] == 2
                          ? Icons.check_circle_outline
                          : r['status'] == 1
                              ? Icons.play_circle_outline
                              : Icons.radio_button_unchecked),
                      title: Text(r['title'] as String),
                      subtitle: Text(
                          '${(r['track'] as String).isEmpty ? 'بلا مسار' : r['track']} • '
                          '${_statusLabels[ProgressTracking.statusKey(r['status'] as int)]}'
                          '${r['updatedAt'] == null ? '' : ' • ${_stamp(r['updatedAt'] as String)}'}')))),
            const HorizonSectionHeader(
                title: 'الدروس قيد الدراسة',
                icon: Icons.play_circle_outline,
                subtitle: 'حرّك الشريط لتسجيل موضعك داخل كل درس'),
            if (inProgress.isEmpty)
              const HorizonEmptyState(
                  icon: Icons.play_circle_outline,
                  title: 'لا توجد دروس قيد الدراسة')
            else
              ...inProgress.map((row) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PositionRow(
                    key: ValueKey('${row['id']}_${row['position']}'),
                    title: row['title'] as String,
                    track: row['track'] as String,
                    initial: row['position'] as int,
                    onSave: (percent) =>
                        _savePosition(row['id'] as String, percent),
                  ))),
            const HorizonSectionHeader(
                title: 'المتطلبات السابقة',
                icon: Icons.account_tree_outlined,
                subtitle: 'حدد الدروس التي يجب إكمالها قبل كل درس'),
            if (!hasLessons)
              const HorizonEmptyState(
                  icon: Icons.account_tree_outlined,
                  title: 'لا توجد دروس في مخطط التعلم')
            else
              FilledButton.tonalIcon(
                onPressed: () => _openPrerequisiteEditor(context),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('تحرير متطلبات درس'),
              ),
            if (lockedRows.isNotEmpty) ...[
              const HorizonSectionHeader(
                  title: 'دروس مقفلة',
                  icon: Icons.lock_outline,
                  subtitle: 'دروس لم تكتمل ومتطلباتها السابقة غير مستوفاة'),
              ...lockedRows.map((r) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonListRow(
                      leading: const Icon(Icons.lock_outline),
                      title: Text(r['title'] ?? 'عنصر دراسي'),
                      subtitle: Text('يتطلب: ${r['requires']}')))),
            ],
            const HorizonSectionHeader(
                title: 'تقييمات بلا مسار',
                icon: Icons.assignment_outlined,
                subtitle:
                    'اختر المسار لكل تقييم ليدخل في نسبته. التقييم الجديد يُختار مساره قبل بدئه.'),
            if (unlinked.isEmpty)
              const HorizonEmptyState(
                  icon: Icons.task_alt_outlined,
                  title: 'كل التقييمات مرتبطة بمسار')
            else
              ...unlinked.map((a) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonPanel(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        Text(
                            '${a['percent']}٪ — ${a['correct']} من ${a['total']}',
                            style: theme.textTheme.titleSmall),
                        Text(_stamp(a['completedAt']?.toString()),
                            style: theme.textTheme.bodySmall),
                        const SizedBox(height: 6),
                        TrackPicker(
                            nodes: nodes,
                            value: '',
                            onChanged: (v) => _assignAssessmentTrack(
                                a['source'] as String, a['id'].toString(), v)),
                      ])))),
            const HorizonSectionHeader(
                title: 'دليل الإنجاز',
                icon: Icons.verified_outlined,
                subtitle: 'الدروس المكتملة مع وقت إكمالها المسجل'),
            if (evidence.isEmpty)
              const HorizonEmptyState(
                  icon: Icons.inbox_outlined, title: 'لا توجد دروس مكتملة بعد')
            else
              ...evidence.map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonListRow(
                      leading: const Icon(Icons.check_circle_outline),
                      title: Text(e['title'] ?? 'عنصر دراسي'),
                      subtitle: Text(
                          '${e['track']!.isEmpty ? 'بلا مسار' : e['track']} • ${_stamp(e['at'])}')))),
          ]),
    );
  }
}

class _PositionRow extends StatefulWidget {
  const _PositionRow(
      {super.key,
      required this.title,
      required this.track,
      required this.initial,
      required this.onSave});

  final String title;
  final String track;
  final int initial;
  final ValueChanged<int> onSave;

  @override
  State<_PositionRow> createState() => _PositionRowState();
}

class _PositionRowState extends State<_PositionRow> {
  late int _value = widget.initial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HorizonPanel(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.title, style: theme.textTheme.titleMedium),
      if (widget.track.isNotEmpty)
        Text(widget.track, style: theme.textTheme.labelLarge),
      Slider(
        value: _value.toDouble(),
        min: 0,
        max: 100,
        divisions: 20,
        label: '$_value%',
        onChanged: (v) => setState(() => _value = v.round()),
        onChangeEnd: (v) => widget.onSave(v.round()),
      ),
      Text('موضعك داخل الدرس: $_value%'),
    ]));
  }
}
