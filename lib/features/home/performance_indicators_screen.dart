import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/learning/performance_indicators.dart';
import '../../core/learning/performance_comparison.dart';
import '../../core/learning/performance_quality.dart';
import '../../core/learning/performance_audit.dart';
import '../../core/learning/performance_learning_trajectory.dart';
import '../../core/learning/performance_enterprise_snapshot.dart';
import '../../core/learning/performance_reconciliation.dart';
import '../../core/learning/performance_filter_assurance.dart';
import '../../core/learning/performance_learning_evidence.dart';
import '../../core/learning/performance_skill_evidence.dart';
import '../../core/learning/performance_skill_guidance.dart';
import '../../core/learning/performance_question_integrity.dart';
import '../../core/learning/performance_skill_trends.dart';
import '../../core/learning/performance_enterprise_report.dart';
import '../../core/learning/performance_error_diagnostics.dart';
import '../../core/learning/performance_reference_benchmark.dart';
import '../../core/learning/performance_dashboard_insights.dart';
import '../../core/learning/study_plan.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

class PerformanceIndicatorsScreen extends StatefulWidget {
  const PerformanceIndicatorsScreen({super.key, required this.store});

  final LocalStore store;

  @override
  State<PerformanceIndicatorsScreen> createState() =>
      _PerformanceIndicatorsScreenState();
}

class _PerformanceIndicatorsScreenState
    extends State<PerformanceIndicatorsScreen> {
  DateTime? customStart;
  DateTime? customEnd;
  int days = 7;
  int hours = 0;
  int minutes = 0;
  Duration get selectedDuration => customStart != null && customEnd != null
      ? customEnd!.difference(customStart!)
      : Duration(days: days, hours: hours, minutes: minutes);
  DateTime get windowEnd => customEnd ?? DateTime.now();
  DateTime get windowStart =>
      customStart ?? windowEnd.subtract(selectedDuration);
  bool get customWindow => customStart != null && customEnd != null;
  String get durationLabel => customWindow
      ? '${_stamp(customStart!.toIso8601String())} ← ${_stamp(customEnd!.toIso8601String())}'
      : '$days يوم، $hours ساعة، $minutes دقيقة';
  String subject = 'all';
  String track = 'all';
  String kind = 'all';
  String priority = 'all';
  String taskStatus = 'all';
  String chart = 'bars';
  int warnBelow = 60;
  String source = 'all';
  bool medianAverage = false;
  int? selectedSkillBucket;
  String? selectedSkillId;
  bool sortSkillsByAccuracy = false;
  int? selectedTrendIndex;
  int trendBucketCount = 8;
  bool showTrendEvidence = false;
  final TransformationController trendTransform = TransformationController();
  int? benchmarkSize;
  Map<String, dynamic>? benchmarkResult;

  @override
  void dispose() {
    trendTransform.dispose();
    super.dispose();
  }

  void _resetFilters() => setState(() {
        customStart = null;
        customEnd = null;
        days = 7;
        hours = 0;
        minutes = 0;
        subject = 'all';
        track = 'all';
        kind = 'all';
        priority = 'all';
        taskStatus = 'all';
        chart = 'bars';
        warnBelow = 60;
        source = 'all';
        medianAverage = false;
      });

  Future<DateTime?> _pickDateAndTime(DateTime initial) async {
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context,
        initialDate: initial.isAfter(now) ? now : initial,
        firstDate: DateTime(2000),
        lastDate: now);
    if (date == null || !mounted) return null;
    final time = await horizonShowTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null || !mounted) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _chooseCustomWindow() async {
    final start = await _pickDateAndTime(customStart ?? windowStart);
    if (start == null || !mounted) return;
    final end = await _pickDateAndTime(customEnd ?? DateTime.now());
    if (end == null || !mounted) return;
    final error =
        PerformanceIndicators.validateWindow(start, end, DateTime.now());
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    setState(() {
      customStart = start;
      customEnd = end;
    });
  }

  static const _priorityLabels = {
    'all': 'الكل',
    'high': 'عالية',
    'normal': 'عادية',
    'low': 'منخفضة'
  };
  static const _taskStatusLabels = {
    'all': 'كل الحالات',
    'open': 'غير منجزة',
    'done': 'منجزة'
  };
  static const _chartLabels = {'bars': 'أعمدة', 'line': 'خطي', 'donut': 'حلقي'};
  static const _sourceLabels = {
    'all': 'كل المصادر',
    'self': 'ذاتي',
    'objective': 'موضوعي'
  };
  static const _averageLabels = {'mean': 'المتوسط الحسابي', 'median': 'الوسيط'};

  /// Self-reported history plus objective attempts, which are stored under their own key.
  List<Map<String, dynamic>> _allAssessments() => [
        if (source != 'objective')
          ...widget.store.readRecords(AssessmentEngine.historyKey),
        if (source != 'self')
          ...widget.store.readRecords(ObjectiveQuiz.attemptsKey),
      ];

  Map<String, List<Map<String, dynamic>>> _scope({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required List<Map<String, dynamic>> nodes,
  }) =>
      PerformanceQuality.filter(
          plan: plan,
          progress: progress,
          assessments: assessments,
          nodes: nodes,
          subject: subject,
          track: track,
          priority: priority,
          status: taskStatus,
          source: source);

  /// Average of self-reported assessments only. Objective attempts are excluded so the label stays true.
  int? _selfAverage(List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> progress, DateTime now) {
    if (source == 'objective') return null;
    final scope = _scope(
        plan: const [],
        progress: progress,
        assessments: widget.store.readRecords(AssessmentEngine.historyKey),
        nodes: nodes);
    return PerformanceIndicators.averageForDuration(
        assessments: scope['assessments']!,
        now: now,
        duration: selectedDuration,
        median: medianAverage);
  }

  String _stamp(String? iso) {
    final at = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (at == null) return 'وقت غير معروف';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
  }

  Widget _indicator(String kindKey, String label, int current, int previous,
          String rule) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: HorizonListRow(
              leading: const Icon(Icons.insights_outlined),
              title: Text(label),
              subtitle: Text(
                  '${PerformanceIndicators.compare(current, previous)}\n$rule'),
              isThreeLine: true,
              onTap: () => _showSources(kindKey, label, rule),
              trailing: Text('$current',
                  style: Theme.of(context).textTheme.titleLarge)));

  /// Opens the stored records behind an indicator, limited to the same window and subject the count uses.
  void _showSources(String kindKey, String label, String rule) {
    final nodes = widget.store.readRecords(LearningGraph.key);
    final scope = _scope(
        plan: widget.store.readRecords(StudyPlan.key),
        progress: widget.store.readRecords(LessonProgress.key),
        assessments: _allAssessments(),
        nodes: nodes);
    final rows = PerformanceIndicators.sourcesForDuration(
        kind: kindKey,
        plan: scope['plan']!,
        progress: scope['progress']!,
        nodes: nodes,
        assessments: scope['assessments']!,
        now: windowEnd,
        duration: selectedDuration);
    horizonShowBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => DraggableScrollableSheet(
              initialChildSize: 0.7,
              minChildSize: 0.4,
              maxChildSize: 0.95,
              expand: false,
              builder: (ctx, scroll) => HorizonListView.children(
                  controller: scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    HorizonSectionHeader(
                        title: 'مصدر: $label',
                        icon: Icons.source_outlined,
                        subtitle: 'عدد السجلات: ${rows.length}'),
                    HorizonNotice(
                        icon: Icons.info_outline,
                        title: 'كيف يُحسب هذا الرقم؟',
                        body: rule),
                    if (rows.isEmpty)
                      const HorizonEmptyState(
                          icon: Icons.inbox_outlined,
                          title: 'لا توجد سجلات لهذه الفترة والمادة'),
                    ...rows.map((r) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: HorizonListRow(
                            leading: const Icon(Icons.article_outlined),
                            title: Text(r['title'] ?? 'سجل'),
                            subtitle: Text(
                                '${r['detail'] ?? ''} • ${_stamp(r['at'])}')))),
                  ]),
            ));
  }

  String _reportText() {
    final nodes = widget.store.readRecords(LearningGraph.key);
    final progress = widget.store.readRecords(LessonProgress.key);
    final assessments = _allAssessments();
    final scope = _scope(
        plan: widget.store.readRecords(StudyPlan.key),
        progress: progress,
        assessments: assessments,
        nodes: nodes);
    final now = windowEnd;
    final counts = PerformanceIndicators.countsForDuration(
        plan: scope['plan']!,
        progress: scope['progress']!,
        assessments: scope['assessments']!,
        now: now,
        duration: selectedDuration);
    final average = _selfAverage(nodes, progress, now);
    final labels = [
      if (track != 'all') 'المسار: $track',
      if (subject != 'all') subject
    ];
    final subjectLabel =
        '${labels.isEmpty ? 'كل المواد والمسارات' : labels.join('، ')} • الفترة الدقيقة: $durationLabel';
    return PerformanceIndicators.reportText(
            days: days,
            subjectLabel: subjectLabel,
            counts: counts,
            average: average,
            completion: PerformanceIndicators.subjectCompletion(
                nodes: nodes, progress: progress))
        .replaceFirst('الفترة: آخر $days يوماً', 'الفترة: $durationLabel');
  }

  /// Saves the indicator report as a .txt file, using the same save dialog as the dashboard report.
  Future<void> _exportReport() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ تقرير المؤشرات',
          fileName: 'performance_report.txt',
          bytes: Uint8List.fromList(utf8.encode(_reportText())),
          type: FileType.custom,
          allowedExtensions: ['txt']);
      if (path == null) return;
      messenger.showSnackBar(const SnackBar(content: Text('تم حفظ التقرير')));
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('تعذر حفظ التقرير: ${describeError(e)}')));
    }
  }

  Future<void> _exportCsv() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final nodes = widget.store.readRecords(LearningGraph.key);
      final progress = widget.store.readRecords(LessonProgress.key);
      final assessments = _allAssessments();
      final rows = <Map<String, dynamic>>[
        if (subject == 'all')
          for (final row in PerformanceComparison.compareSubjects(
              nodes: nodes,
              progress: progress,
              assessments: assessments,
              end: windowEnd,
              duration: selectedDuration,
              track: track))
            {...row, 'group': 'subject'},
        if (track == 'all')
          for (final row in PerformanceComparison.compareTracks(
              nodes: nodes,
              progress: progress,
              assessments: assessments,
              end: windowEnd,
              duration: selectedDuration,
              subject: subject))
            {...row, 'group': 'track'},
      ];
      final csv = PerformanceComparison.csv(
          start: windowStart.toIso8601String(),
          end: windowEnd.toIso8601String(),
          subject: subject,
          track: track,
          priority: priority,
          status: taskStatus,
          source: source,
          rows: rows);
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير مقارنات الأداء CSV',
          fileName: 'performance_comparison.csv',
          bytes: Uint8List.fromList(utf8.encode(csv)),
          type: FileType.custom,
          allowedExtensions: ['csv']);
      if (path != null) {
        messenger
            .showSnackBar(const SnackBar(content: Text('تم تصدير المقارنات')));
      }
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('تعذر تصدير CSV: ${describeError(e)}')));
    }
  }

  Widget _comparisonRow(Map<String, dynamic> row) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: HorizonListRow(
          leading: const Icon(Icons.compare_arrows_outlined),
          title: Text(row['name'].toString()),
          subtitle: Text(
              'الدروس: ${row['lessons']} (السابق ${row['previousLessons']}) • '
              'التقييمات: ${row['assessments']} (السابق ${row['previousAssessments']})')));

  Widget _summaryMetric(String title, String value) => SizedBox(
      width: 135,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        Text(value, style: Theme.of(context).textTheme.titleLarge),
      ]));

  /// Bars for each day of the window; the tallest day sets the scale.
  Widget _trend(
      ThemeData theme, List<int> daily, DateTime firstDay, DateTime today) {
    final peak = daily.reduce((a, b) => a > b ? a : b);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (chart == 'line')
        SizedBox(
            height: 130,
            child: CustomPaint(
                size: Size.infinite,
                painter: _LinePainter(daily, theme.colorScheme.primary)))
      else
        SizedBox(
            height: 130,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final count in daily)
                Expanded(
                    child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text('$count', style: theme.textTheme.labelSmall),
                        const SizedBox(height: 4),
                        Container(
                            height: peak == 0 ? 2 : 90 * count / peak + 2,
                            decoration: BoxDecoration(
                                color: theme.colorScheme.primary,
                                borderRadius: BorderRadius.circular(4))),
                      ]),
                )),
            ])),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('${firstDay.day}/${firstDay.month}',
            style: theme.textTheme.labelSmall),
        Text('${today.day}/${today.month}', style: theme.textTheme.labelSmall),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = widget.store.readRecords(StudyPlan.key);
    final progress = widget.store.readRecords(LessonProgress.key);
    final assessments = _allAssessments();
    final nodes = widget.store.readRecords(LearningGraph.key);
    final subjects =
        PerformanceIndicators.subjects(nodes: nodes, assessments: assessments);
    final tracks = PerformanceIndicators.tracks(nodes);
    final scope = _scope(
        plan: plan, progress: progress, assessments: assessments, nodes: nodes);
    final now = windowEnd;
    final counts = PerformanceIndicators.countsForDuration(
        plan: scope['plan']!,
        progress: scope['progress']!,
        assessments: scope['assessments']!,
        now: now,
        duration: selectedDuration);
    final average = _selfAverage(nodes, progress, now);
    final daily = PerformanceComparison.taskBuckets(
        scope['plan']!, windowStart, windowEnd);
    final today = windowEnd;
    final firstDay = windowStart;
    final showTasks = kind == 'all' || kind == 'tasks';
    final showLessons = kind == 'all' || kind == 'lessons';
    final showAssessments = kind == 'all' || kind == 'assessments';
    final completion = PerformanceDashboardInsights.completionPercent(counts);
    final quality = PerformanceQuality.summarize(
        plan: scope['plan']!,
        progress: scope['progress']!,
        assessments: scope['assessments']!,
        start: windowStart,
        end: windowEnd);
    final audit = PerformanceAudit.inspect(
        tasks: scope['plan']!,
        lessons: scope['progress']!,
        assessments: scope['assessments']!,
        start: windowStart,
        end: windowEnd);
    final trajectory = PerformanceLearningTrajectory.summarize(
        tasks: scope['plan']!,
        lessons: scope['progress']!,
        assessments: scope['assessments']!,
        start: windowStart,
        end: windowEnd);
    final enterprise = PerformanceEnterpriseSnapshot.summarize(
        tasks: scope['plan']!,
        lessons: scope['progress']!,
        assessments: scope['assessments']!,
        start: windowStart,
        end: windowEnd);
    final enterpriseBuckets = PerformanceEnterpriseSnapshot.buckets(
        tasks: scope['plan']!,
        lessons: scope['progress']!,
        assessments: scope['assessments']!,
        start: windowStart,
        end: windowEnd);
    final reconciliation = PerformanceReconciliation.verify(
        tasks: scope['plan']!,
        lessons: scope['progress']!,
        assessments: scope['assessments']!,
        start: windowStart,
        end: windowEnd);
    final filterAssurance = PerformanceFilterAssurance.inspect(
        plan: plan,
        progress: progress,
        assessments: assessments,
        nodes: nodes,
        start: windowStart,
        end: windowEnd,
        subject: subject,
        track: track);
    final learningSubjects = PerformanceLearningEvidence.subjects(
        assessments: scope['assessments']!, start: windowStart, end: windowEnd);
    final learningTimeline = PerformanceLearningEvidence.timeline(
        assessments: scope['assessments']!, start: windowStart, end: windowEnd);
    final referenceChecks = PerformanceLearningEvidence.referenceChecks();
    final skillEvidence = PerformanceSkillEvidence.analyze(
        attempts: widget.store.readRecords(ObjectiveQuiz.attemptsKey),
        start: windowStart,
        end: windowEnd,
        track: track,
        subject: subject);
    final skillRows = skillEvidence['skills'] as List;
    final repeatedErrors = skillEvidence['repeatedErrors'] as List;
    final skillGuidance =
        PerformanceSkillGuidance.analyze(evidence: skillEvidence, nodes: nodes);
    final questionIntegrity = PerformanceQuestionIntegrity.inspect(
        questions: widget.store.readRecords(ObjectiveQuiz.questionsKey),
        attempts: widget.store.readRecords(ObjectiveQuiz.attemptsKey),
        nodes: nodes,
        start: windowStart,
        end: windowEnd,
        track: track);
    final skillTrend = PerformanceSkillTrends.buckets(
        attempts: widget.store.readRecords(ObjectiveQuiz.attemptsKey),
        start: windowStart,
        end: windowEnd,
        track: track,
        skillId: selectedSkillId,
        count: trendBucketCount);
    final errorDiagnostics = PerformanceErrorDiagnostics.analyze(
        attempts: widget.store.readRecords(ObjectiveQuiz.attemptsKey),
        integrity: questionIntegrity,
        start: windowStart,
        end: windowEnd,
        track: track);
    final enterpriseReport = PerformanceEnterpriseReport.assemble(
        start: windowStart,
        end: windowEnd,
        integrity: questionIntegrity,
        skills: skillEvidence,
        guidance: skillGuidance,
        trend: skillTrend,
        filters: {
          'subject': subject,
          'track': track,
          'kind': kind,
          'priority': priority,
          'taskStatus': taskStatus,
          'source': source,
          'selectedSkillId': selectedSkillId ?? 'all',
          'trendBucketCount': trendBucketCount,
        });
    final guidedSkills =
        List<Map<String, dynamic>>.from(skillGuidance['skills'] as List);
    if (sortSkillsByAccuracy) {
      guidedSkills.sort(
          (a, b) => (a['accuracy'] as num).compareTo(b['accuracy'] as num));
    }
    final recommendations = PerformanceDashboardInsights.recommendations(
        counts: counts,
        selfAverage: average,
        warningThreshold: warnBelow,
        tasksVisible: showTasks,
        lessonsVisible: showLessons,
        assessmentsVisible: showAssessments);
    final activeFilters = subject != 'all' ||
        track != 'all' ||
        kind != 'all' ||
        priority != 'all' ||
        taskStatus != 'all' ||
        source != 'all' ||
        customWindow ||
        days != 7 ||
        hours != 0 ||
        minutes != 0 ||
        medianAverage ||
        warnBelow != 60 ||
        chart != 'bars';

    return Scaffold(
      appBar: AcademyAppBar(title: const Text('مؤشرات الأداء')),
      body: HorizonListView.children(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            HorizonSectionHeader(
                title: 'مركز تحليل الأداء',
                icon: Icons.analytics_outlined,
                subtitle:
                    'مؤشرات من سجلات الجهاز مع مقارنة بالفترة السابقة ومصادر قابلة للمراجعة'),
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: () => setState(() {}),
                  icon: const Icon(Icons.refresh),
                  label: const Text('تحديث البيانات')),
              OutlinedButton.icon(
                  onPressed: activeFilters ? _resetFilters : null,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: const Text('إعادة ضبط الفلاتر')),
            ]),
            const SizedBox(height: 8),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('التحكم الدقيق بالفترة الزمنية',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                      'اختر مدة متحركة، أو حدد تاريخ وساعة البداية والنهاية بنفسك.'),
                  HorizonFlow(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                        onPressed: _chooseCustomWindow,
                        icon: const Icon(Icons.date_range_outlined),
                        label: const Text('تحديد البداية والنهاية بالساعة')),
                    if (customWindow)
                      OutlinedButton.icon(
                          onPressed: () => setState(() {
                                customStart = null;
                                customEnd = null;
                              }),
                          icon: const Icon(Icons.restore),
                          label: const Text('العودة إلى المدة المتحركة')),
                  ]),
                  if (customWindow) Text('النطاق المحدد: $durationLabel'),
                  const SizedBox(height: 10),
                  if (!customWindow)
                    Wrap(spacing: 12, runSpacing: 8, children: [
                      SizedBox(
                          width: 120,
                          child: AcademyDropdownFormField<int>(
                            isExpanded: true,
                            initialValue: days,
                            decoration:
                                const InputDecoration(labelText: 'الأيام'),
                            items: [
                              for (var i = 0; i <= 365; i++)
                                DropdownMenuItem(value: i, child: Text('$i'))
                            ],
                            onChanged: (v) {
                              if (v != null &&
                                  (v > 0 || hours > 0 || minutes > 0)) {
                                setState(() => days = v);
                              }
                            },
                          )),
                      SizedBox(
                          width: 120,
                          child: AcademyDropdownFormField<int>(
                            isExpanded: true,
                            initialValue: hours,
                            decoration:
                                const InputDecoration(labelText: 'الساعات'),
                            items: [
                              for (var i = 0; i < 24; i++)
                                DropdownMenuItem(value: i, child: Text('$i'))
                            ],
                            onChanged: (v) {
                              if (v != null &&
                                  (days > 0 || v > 0 || minutes > 0)) {
                                setState(() => hours = v);
                              }
                            },
                          )),
                      SizedBox(
                          width: 120,
                          child: AcademyDropdownFormField<int>(
                            isExpanded: true,
                            initialValue: minutes,
                            decoration:
                                const InputDecoration(labelText: 'الدقائق'),
                            items: [
                              for (var i = 0; i < 60; i++)
                                DropdownMenuItem(value: i, child: Text('$i'))
                            ],
                            onChanged: (v) {
                              if (v != null &&
                                  (days > 0 || hours > 0 || v > 0)) {
                                setState(() => minutes = v);
                              }
                            },
                          )),
                    ]),
                  const SizedBox(height: 8),
                  Text(customWindow
                      ? 'الفترة المختارة: $durationLabel'
                      : 'الفترة المختارة: $durationLabel • حتى الآن'),
                ])),
            if (subjects.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final name in ['all', ...subjects])
                  ChoiceChip(
                      label: Text(name == 'all' ? 'كل المواد' : name),
                      selected: subject == name,
                      onSelected: (_) => setState(() => subject = name)),
              ]),
            ],
            const SizedBox(height: 8),
            if (tracks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final name in ['all', ...tracks])
                  ChoiceChip(
                      label: Text(name == 'all' ? 'كل المسارات' : name),
                      selected: track == name,
                      onSelected: (_) => setState(() => track = name)),
              ]),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in const [
                ['all', 'كل الأنواع'],
                ['tasks', 'مهام'],
                ['lessons', 'دروس'],
                ['assessments', 'تقييمات']
              ])
                ChoiceChip(
                    label: Text(f[1]),
                    selected: kind == f[0],
                    onSelected: (_) => setState(() => kind = f[0])),
            ]),
            if (showTasks) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final entry in _priorityLabels.entries)
                  ChoiceChip(
                      label: Text('أولوية: ${entry.value}'),
                      selected: priority == entry.key,
                      onSelected: (_) => setState(() => priority = entry.key)),
                for (final entry in _taskStatusLabels.entries)
                  ChoiceChip(
                      label: Text(entry.value),
                      selected: taskStatus == entry.key,
                      onSelected: (_) =>
                          setState(() => taskStatus = entry.key)),
              ]),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final entry in _sourceLabels.entries)
                ChoiceChip(
                    label: Text('مصدر: ${entry.value}'),
                    selected: source == entry.key,
                    onSelected: (_) => setState(() => source = entry.key)),
              for (final entry in _averageLabels.entries)
                ChoiceChip(
                    label: Text(entry.value),
                    selected: medianAverage == (entry.key == 'median'),
                    onSelected: (_) =>
                        setState(() => medianAverage = entry.key == 'median')),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final entry in _chartLabels.entries)
                ChoiceChip(
                    label: Text('مخطط ${entry.value}'),
                    selected: chart == entry.key,
                    onSelected: (_) => setState(() => chart = entry.key)),
            ]),
            Text('عتبة تحذير المتوسط: $warnBelow%'),
            Slider(
                value: warnBelow.toDouble(),
                min: 40,
                max: 80,
                divisions: 8,
                label: '$warnBelow%',
                onChanged: (v) => setState(() => warnBelow = v.round())),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'ملخص الفترة',
                icon: Icons.dashboard_outlined,
                subtitle: 'تفسير مباشر للأرقام المحسوبة من النطاق المحدد'),
            HorizonPanel(
                child: HorizonFlow(spacing: 16, runSpacing: 12, children: [
              if (showTasks)
                _summaryMetric('إنجاز المخطط',
                    completion == null ? 'لا بيانات' : '$completion%'),
              if (showTasks)
                _summaryMetric('مهام منجزة', '${counts['tasks'] ?? 0}'),
              if (showLessons)
                _summaryMetric('دروس مكتملة', '${counts['lessons'] ?? 0}'),
              if (showAssessments)
                _summaryMetric(
                    'تقييمات مسجلة', '${counts['assessments'] ?? 0}'),
            ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'جودة التعلم والالتزام الدراسي',
                icon: Icons.fact_check_outlined,
                subtitle:
                    'مؤشرات وصفية قابلة للمراجعة من السجلات المحددة بالفترة والمرشحات'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Wrap(spacing: 16, runSpacing: 12, children: [
                    if (showAssessments) ...[
                      _summaryMetric('اختبارات موضوعية',
                          '${quality['objectiveAttempts']}'),
                      _summaryMetric(
                          'متوسط التصحيح الآلي',
                          quality['objectiveAverage'] == null
                              ? 'لا بيانات'
                              : '${quality['objectiveAverage']}%'),
                      _summaryMetric(
                          'تقييمات ذاتية', '${quality['selfAssessments']}'),
                      _summaryMetric(
                          'متوسط التقييم الذاتي',
                          quality['selfAverage'] == null
                              ? 'لا بيانات'
                              : '${quality['selfAverage']}%'),
                    ],
                    if (showLessons)
                      _summaryMetric(
                          'دروس مكتملة', '${quality['lessonsCompleted']}'),
                    if (showTasks) ...[
                      _summaryMetric(
                          'المهام المجدولة', '${quality['scheduledTasks']}'),
                      _summaryMetric(
                          'نسبة الإنجاز',
                          quality['completionRate'] == null
                              ? 'لا بيانات'
                              : '${quality['completionRate']}%'),
                      _summaryMetric(
                          'إنجاز في الموعد',
                          quality['onTimeRate'] == null
                              ? 'لا بيانات'
                              : '${quality['onTimeRate']}%'),
                      _summaryMetric(
                          'متأخرة وغير منجزة', '${quality['overdueOpen']}'),
                      _summaryMetric('إنجاز دون وقت مسجل',
                          '${quality['completedMissingTime']}'),
                    ],
                  ]),
                  const SizedBox(height: 8),
                  const Text(
                      'نتائج الاختبارات المصححة آليًا منفصلة عن التقييم الذاتي. '
                      'المهام المجدولة تُقاس باليوم لأن تاريخ استحقاقها لا يحتوي على ساعة. '
                      'المتوسطات لا تعني إثبات الإتقان.'),
                ])),
            if (showTasks && (quality['overdueOpen'] ?? 0) > 0)
              HorizonNotice(
                  icon: Icons.event_busy_outlined,
                  title: 'التزام يحتاج مراجعة',
                  body:
                      'توجد ${quality['overdueOpen']} مهام غير منجزة تجاوزت تاريخ استحقاقها في نطاق التقويم المختار.'),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'استمرارية التعلم واتجاه النتائج',
                icon: Icons.timeline_outlined,
                subtitle:
                    'نشاط مسجل ضمن الفترة المختارة؛ مقارنة أول وآخر نصف من المحاولات الموضوعية عند توفر 4 محاولات'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Wrap(spacing: 16, runSpacing: 12, children: [
                    _summaryMetric('أيام النشاط',
                        '${trajectory['activeDays']} / ${trajectory['calendarDays']}'),
                    _summaryMetric('تغطية أيام الفترة',
                        '${trajectory['activityCoveragePercent']}%'),
                    _summaryMetric('سلسلة النشاط حتى نهاية الفترة',
                        '${trajectory['endingStreakDays']} يوم'),
                    _summaryMetric('أحداث التعلم المسجلة',
                        '${trajectory['activityEvents']}'),
                    if (showAssessments) ...[
                      _summaryMetric('محاولات موضوعية صالحة',
                          '${trajectory['objectiveSamples']}'),
                      _summaryMetric(
                          'تغير متوسط التصحيح',
                          trajectory['objectiveChangePoints'] == null
                              ? 'بيانات غير كافية'
                              : '${trajectory['objectiveChangePoints']} نقطة مئوية'),
                    ],
                  ]),
                  const SizedBox(height: 8),
                  const Text(
                      'أيام النشاط تحسب من أوقات الإنجاز المسجلة فقط، ولا تثبت الحضور أو الإتقان. '
                      'الفترة القصيرة قد تغطي جزءًا من اليوم؛ لذلك نسبة التغطية وصفية وليست نسبة التزام رسمية.'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final content = PerformanceLearningTrajectory.csv(
                              start: windowStart,
                              end: windowEnd,
                              metrics: trajectory,
                              filters: {
                                'subject': subject,
                                'track': track,
                                'kind': kind,
                                'priority': priority,
                                'task_status': taskStatus,
                                'source': source
                              });
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'حفظ تقرير استمرارية التعلم',
                              fileName: 'performance_learning_trajectory.csv',
                              bytes: Uint8List.fromList(utf8.encode(content)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content:
                                    Text('تم حفظ تقرير استمرارية التعلم')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر حفظ التقرير: ${describeError(e)}')));
                        }
                      },
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تصدير الاستمرارية والاتجاه CSV')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'مصفوفة ضمان الفلاتر',
                icon: Icons.rule_folder_outlined,
                subtitle:
                    'فحص 36 تركيبة من الأولوية والحالة ومصدر التقييم مع مطابقة المحركات'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(
                      'تركيبات مفحوصة: ${filterAssurance['checked']} • متطابقة: ${filterAssurance['passed']} • اختلافات: ${filterAssurance['failed']}',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(filterAssurance['failed'] == 0
                      ? 'لم تُكتشف اختلافات في الفحوص الحسابية الحالية. لا يغني ذلك عن اختبارات Flutter والأجهزة.'
                      : 'تم اكتشاف اختلافات: ${(filterAssurance['failures'] as List).take(6).join('، ')}'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final csv =
                              PerformanceFilterAssurance.csv(filterAssurance);
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'تصدير نتائج مصفوفة الفلاتر',
                              fileName: 'performance_filter_assurance.csv',
                              bytes: Uint8List.fromList(utf8.encode(csv)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ تقرير مصفوفة الفلاتر')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر تصدير التقرير: ${describeError(e)}')));
                        }
                      },
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تصدير نتائج جميع التركيبات CSV')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'مركز المطابقة والتحقق المتقاطع',
                icon: Icons.fact_check_outlined,
                subtitle:
                    'سبعة فحوص مستقلة بين الأرقام والشرائح الزمنية وجودة التعلم'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(
                      reconciliation['passed'] == true
                          ? 'اجتازت البيانات الحالية فحوص المطابقة السبعة.'
                          : 'توجد اختلافات بين طرق الحساب؛ راجع السجلات قبل الاعتماد.',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final check
                      in (reconciliation['checks'] as Map<String, bool>)
                          .entries)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(children: [
                          Icon(
                              check.value
                                  ? Icons.check_circle_outline
                                  : Icons.error_outline,
                              color: check.value
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.error,
                              size: 19),
                          const SizedBox(width: 8),
                          Expanded(child: Text(check.key.replaceAll('_', ' '))),
                          Text(check.value ? 'متطابق' : 'اختلاف'),
                        ])),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final csv =
                              PerformanceReconciliation.csv(reconciliation);
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'تصدير تقرير مطابقة المؤشرات',
                              fileName: 'performance_reconciliation.csv',
                              bytes: Uint8List.fromList(utf8.encode(csv)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ تقرير المطابقة')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر تصدير تقرير المطابقة: ${describeError(e)}')));
                        }
                      },
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تصدير دليل المطابقة CSV')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'مركز أدلة الأداء والتحليل الموحّد',
                icon: Icons.assessment_outlined,
                subtitle:
                    'تحليل توزيع نتائج الاختبارات والنشاط الزمني باستخدام نفس الفترة والمرشحات'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Wrap(spacing: 16, runSpacing: 12, children: [
                    if (showAssessments) ...[
                      _summaryMetric('محاولات موضوعية صالحة',
                          '${enterprise['validObjectiveAttempts']}'),
                      _summaryMetric('نتائج أقل من 60%',
                          '${enterprise['lowScoreAttempts']}'),
                      _summaryMetric('نتائج 80% فأعلى',
                          '${enterprise['highScoreAttempts']}'),
                      _summaryMetric(
                          'وسيط النتائج',
                          enterprise['objectiveMedian'] == null
                              ? 'لا بيانات'
                              : '${enterprise['objectiveMedian']}%'),
                      _summaryMetric('درجات موضوعية غير صالحة',
                          '${enterprise['invalidObjectiveScores']}'),
                    ],
                    if (showTasks)
                      _summaryMetric('إنجاز مهام موثق بالوقت',
                          '${enterprise['timestampedTaskEvents']}'),
                    if (showLessons)
                      _summaryMetric('إنجاز دروس موثق بالوقت',
                          '${enterprise['timestampedLessonEvents']}'),
                  ]),
                  const SizedBox(height: 8),
                  Text(enterprise['evidenceSufficientForTrend'] == 1
                      ? 'توجد أربع محاولات موضوعية صالحة على الأقل لعرض اتجاه وصفي، ولا يثبت ذلك الإتقان.'
                      : 'لا توجد أربع محاولات موضوعية صالحة؛ لا يمكن الاستدلال على اتجاه موثوق.'),
                  const SizedBox(height: 10),
                  const Text(
                      'توزيع الأحداث على ثماني شرائح زمنية متساوية: مهام / دروس / تقييمات'),
                  for (var i = 0; i < enterpriseBuckets.length; i++)
                    Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                            'الشريحة ${i + 1}: ${showTasks ? enterpriseBuckets[i]['tasks'] : '—'} / '
                            '${showLessons ? enterpriseBuckets[i]['lessons'] : '—'} / '
                            '${showAssessments ? enterpriseBuckets[i]['assessments'] : '—'}')),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final csv = PerformanceEnterpriseSnapshot.csv(
                              start: windowStart,
                              end: windowEnd,
                              filters: {
                                'subject': subject,
                                'track': track,
                                'kind': kind,
                                'priority': priority,
                                'task_status': taskStatus,
                                'source': source
                              },
                              metrics: enterprise,
                              timeline: enterpriseBuckets);
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'تصدير التقرير الموحّد للأداء',
                              fileName: 'performance_enterprise_snapshot.csv',
                              bytes: Uint8List.fromList(utf8.encode(csv)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ تقرير أدلة الأداء')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر حفظ التقرير: ${describeError(e)}')));
                        }
                      },
                      icon: const Icon(Icons.file_download_outlined),
                      label: const Text('تصدير تقرير الأداء الموحّد CSV')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'تدقيق سلامة بيانات المؤشرات',
                icon: Icons.verified_outlined,
                subtitle:
                    'فحص مستقل للسجلات بعد تطبيق مرشحات المادة والمسار والأولوية والحالة والمصدر'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  HorizonFlow(spacing: 16, runSpacing: 12, children: [
                    _summaryMetric('السجلات المفحوصة',
                        '${audit['taskRecords']! + audit['lessonRecords']! + audit['assessmentRecords']!}'),
                    _summaryMetric('مشكلات جودة البيانات',
                        '${PerformanceAudit.issues(audit)}'),
                    _summaryMetric('معرّفات مكررة', '${audit['duplicateIds']}'),
                    _summaryMetric(
                        'إنجاز دون توقيت', '${audit['completedWithoutTime']}'),
                    _summaryMetric('تواريخ غير صالحة',
                        '${audit['invalidTaskDates']! + audit['invalidLessonTimes']! + audit['invalidAssessmentTimes']!}'),
                    _summaryMetric('درجات غير صالحة',
                        '${audit['invalidAssessmentScores']}'),
                  ]),
                  const SizedBox(height: 8),
                  const Text(
                      'التدقيق للعرض فقط ولا يحذف أو يصلح السجلات تلقائيًا. التكرار يُقاس بالمعرّف داخل نوع السجل. '
                      'تاريخ استحقاق المهام قد يكون يومًا دون ساعة؛ لا يُستنتج منه وقت دقيق.'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final content = PerformanceAudit.csv(
                              start: windowStart, end: windowEnd, audit: audit);
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'حفظ تقرير تدقيق المؤشرات',
                              fileName: 'performance_audit.csv',
                              bytes: Uint8List.fromList(utf8.encode(content)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ تقرير التدقيق')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر حفظ تقرير التدقيق: ${describeError(e)}')));
                        }
                      },
                      icon: const Icon(Icons.file_download_outlined),
                      label: const Text('تصدير تدقيق البيانات CSV')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'أدلة التعلم وتحليل النتائج',
                icon: Icons.school_outlined,
                subtitle:
                    'فصل النتائج الموضوعية عن التقييم الذاتي، ومقارنة التغير دون افتراض الإتقان'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('نتائج المواد داخل الفترة المختارة',
                      style: theme.textTheme.titleMedium),
                  if (learningSubjects.isEmpty)
                    const HorizonInlineEmpty(
                        'لا توجد درجات تفصيلية صالحة للمواد في هذه الفترة.'),
                  for (final row in learningSubjects)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  '${row['subject']} • موضوعي ${row['objectiveCount']} • ذاتي ${row['selfCount']}'),
                              Text(
                                  'متوسط موضوعي: ${row['objectiveAverage'] == null ? 'غير متاح' : (row['objectiveAverage'] as double).toStringAsFixed(1)} | '
                                  'متوسط ذاتي: ${row['selfAverage'] == null ? 'غير متاح' : (row['selfAverage'] as double).toStringAsFixed(1)}'),
                              Text(row['enoughEvidence'] == true
                                  ? 'التغير بين نصفي المحاولات الموضوعية: ${(row['objectiveChangePoints'] as double).toStringAsFixed(1)} نقطة مئوية'
                                  : 'بيانات غير كافية لحساب اتجاه موثوق (يلزم 4 محاولات موضوعية).'),
                              Text(
                                  'نتائج موضوعية دون 60%: ${row['lowObjectiveCount']}'),
                            ])),
                  const SizedBox(height: 10),
                  Text('الاتجاه الزمني للنتائج (8 شرائح)',
                      style: theme.textTheme.titleMedium),
                  for (final bucket in learningTimeline)
                    Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: InkWell(
                            onTap: () => setState(() => selectedSkillBucket =
                                selectedSkillBucket == bucket['bucket']
                                    ? null
                                    : bucket['bucket'] as int),
                            child: Column(children: [
                              Row(children: [
                                SizedBox(
                                    width: 65,
                                    child: Text('شريحة ${bucket['bucket']}')),
                                Expanded(
                                    child: LinearProgressIndicator(
                                        value: ((bucket['objectiveAverage']
                                                    as double?) ??
                                                0) /
                                            100)),
                                const SizedBox(width: 8),
                                Text(
                                    'موضوعي ${bucket['objectiveCount']} / ذاتي ${bucket['selfCount']}'),
                              ]),
                              if (selectedSkillBucket == bucket['bucket'])
                                Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                        'متوسط موضوعي: ${bucket['objectiveAverage'] == null ? 'غير متاح' : (bucket['objectiveAverage'] as double).toStringAsFixed(1)}% • متوسط ذاتي: ${bucket['selfAverage'] == null ? 'غير متاح' : (bucket['selfAverage'] as double).toStringAsFixed(1)}%'))
                            ]))),
                  const SizedBox(height: 10),
                  Text(
                      'فحوص مرجعية مستقلة: ${referenceChecks.values.where((v) => v).length} / ${referenceChecks.length}',
                      style: theme.textTheme.titleMedium),
                  const Text(
                      'هذه فحوص حسابية على بيانات مرجعية داخل التطبيق، وليست بديلًا عن تشغيل اختبارات Flutter.'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final csv = PerformanceLearningEvidence.csv(
                              start: windowStart,
                              end: windowEnd,
                              filters: {
                                'subject': subject,
                                'track': track,
                                'kind': kind,
                                'priority': priority,
                                'status': taskStatus,
                                'source': source
                              },
                              subjects: learningSubjects,
                              timeline: learningTimeline,
                              reference: referenceChecks);
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'تقرير أدلة التعلم',
                              fileName: 'performance_learning_evidence.csv',
                              bytes: Uint8List.fromList(utf8.encode(csv)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ تقرير أدلة التعلم')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر تصدير التقرير: ${describeError(e)}')));
                        }
                      },
                      icon: const Icon(Icons.file_download_outlined),
                      label: const Text('تصدير أدلة التعلم والاتجاهات CSV')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'سلامة بنك الأسئلة والأدلة التاريخية',
                icon: Icons.fact_check_outlined,
                subtitle:
                    'تدقيق معرفات الأسئلة والمهارات والإصدارات؛ اختلاف النسخة لا يمحو الدليل التاريخي'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  HorizonFlow(spacing: 12, runSpacing: 8, children: [
                    _summaryMetric(
                        'أدلة مفحوصة', '${questionIntegrity['checked']}'),
                    _summaryMetric(
                        'روابط سليمة', '${questionIntegrity['linked']}'),
                    _summaryMetric('أسئلة مفقودة',
                        '${questionIntegrity['missingQuestion']}'),
                    _summaryMetric('أسئلة مكررة',
                        '${questionIntegrity['duplicateQuestion']}'),
                    _summaryMetric('اختلاف مهارة',
                        '${questionIntegrity['skillMismatch']}'),
                    _summaryMetric('تغيّر إصدار السؤال',
                        '${questionIntegrity['questionVersionChanged']}'),
                    _summaryMetric(
                        'مهارات ناقصة', '${questionIntegrity['missingSkill']}'),
                    _summaryMetric('مهارات ملتبسة',
                        '${questionIntegrity['ambiguousSkill']}'),
                  ]),
                  const SizedBox(height: 8),
                  for (final row in (questionIntegrity['rows'] as List)
                      .where((r) => r['status'] != 'linked')
                      .take(12))
                    ListTile(
                        dense: true,
                        title: Text('سؤال ${row['questionId']}'),
                        subtitle: Text(
                            'محاولة ${row['attemptId']} • ${row['status']}')),
                  OutlinedButton.icon(
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تصدير تدقيق بنك الأسئلة CSV'),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final csv = PerformanceQuestionIntegrity.csv(
                              questionIntegrity, windowStart, windowEnd);
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'تقرير سلامة الأسئلة',
                              fileName: 'performance_question_integrity.csv',
                              bytes: Uint8List.fromList(utf8.encode(csv)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ تقرير سلامة الأسئلة')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر حفظ التقرير: ${describeError(e)}')));
                        }
                      }),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'تشخيص الأخطاء الموثقة واختبارات الحجم',
                icon: Icons.rule_folder_outlined,
                subtitle:
                    'تُعرض فقط الأخطاء المرتبطة بأدلة بنك الأسئلة؛ قياس الأداء اصطناعي وليس اختبار أجهزة'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  HorizonFlow(spacing: 12, runSpacing: 8, children: [
                    _summaryMetric('إجابات مرتبطة',
                        '${errorDiagnostics['verifiedAnswers']}'),
                    _summaryMetric('روابط غير محسومة',
                        '${errorDiagnostics['unresolvedAnswers']}'),
                    _summaryMetric('أدلة غير سليمة',
                        '${errorDiagnostics['malformedEvidence']}'),
                    _summaryMetric('أسئلة بخطأ متكرر',
                        '${(errorDiagnostics['repeatedErrors'] as List).length}'),
                  ]),
                  Text(errorDiagnostics['limitations'].toString(),
                      style: theme.textTheme.bodySmall),
                  for (final error
                      in (errorDiagnostics['repeatedErrors'] as List).take(15))
                    ListTile(
                        dense: true,
                        title: Text(
                            'السؤال ${error['questionId']} • المهارة ${error['skillId']}'),
                        subtitle: Text(
                            '${error['incorrect']} أخطاء من ${error['answers']} إجابة'),
                        trailing: const Icon(Icons.fact_check_outlined)),
                  const Divider(),
                  const Text(
                      'اختبار حسابات البيانات الاصطناعية (1000 / 5000 / 10000 سجل)'),
                  HorizonFlow(spacing: 8, children: [
                    for (final size in [1000, 5000, 10000])
                      OutlinedButton(
                          onPressed: () {
                            final result = PerformanceReferenceBenchmark.run(
                                count: size, start: DateTime(2025, 1, 1));
                            setState(() {
                              benchmarkSize = size;
                              benchmarkResult = result;
                            });
                          },
                          child: Text('$size')),
                  ]),
                  if (benchmarkResult != null)
                    Text(
                        'اختبار $benchmarkSize: ${benchmarkResult!['elapsedMicroseconds']} ميكروثانية؛ '
                        'تطابق العد: ${benchmarkResult!['consistent']}؛ '
                        'الإجابات: ${benchmarkResult!['bucketAnswers']}'),
                  const Text(
                      'الزمن هنا لعمليات الحساب على الجهاز الحالي فقط، وليس زمن رسم الواجهة.'),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'اتجاه إتقان المهارات عبر الزمن',
                icon: Icons.show_chart_outlined,
                subtitle:
                    'اضغط على عمود لرؤية عدد الإجابات؛ الفراغ يعني عدم وجود دليل وليس دقة صفر'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(selectedSkillId == null
                      ? 'جميع المهارات الموثقة'
                      : 'المهارة المختارة: $selectedSkillId'),
                  Wrap(spacing: 8, children: [
                    for (final n in [4, 8, 12, 24])
                      ChoiceChip(
                          label: Text('$n شريحة'),
                          selected: trendBucketCount == n,
                          onSelected: (_) => setState(() {
                                trendBucketCount = n;
                                selectedTrendIndex = null;
                              })),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, children: [
                    TextButton.icon(
                        onPressed: () =>
                            trendTransform.value = Matrix4.identity(),
                        icon: const Icon(Icons.center_focus_strong),
                        label: const Text('إعادة ضبط التكبير')),
                    const Text('اسحب المخطط بإصبعين للتكبير والتحريك'),
                  ]),
                  SizedBox(
                      height: 170,
                      child: ClipRect(
                          child: InteractiveViewer(
                              transformationController: trendTransform,
                              minScale: 1,
                              maxScale: 4,
                              constrained: false,
                              child: SizedBox(
                                  width:
                                      math.max(330.0, trendBucketCount * 38.0),
                                  height: 145,
                                  child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        for (final row in skillTrend)
                                          Expanded(
                                              child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 3),
                                            child: InkWell(
                                                onTap: () => setState(() =>
                                                    selectedTrendIndex =
                                                        row['index'] as int),
                                                child: Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment.end,
                                                    children: [
                                                      Text(
                                                          row['accuracy'] ==
                                                                  null
                                                              ? '—'
                                                              : '${(row['accuracy'] as num).round()}%',
                                                          style: theme.textTheme
                                                              .labelSmall),
                                                      const SizedBox(height: 4),
                                                      Container(
                                                          height: row['accuracy'] ==
                                                                  null
                                                              ? 4
                                                              : (8 +
                                                                  (row['accuracy']
                                                                              as num)
                                                                          .toDouble() *
                                                                      0.9),
                                                          decoration: BoxDecoration(
                                                              color: Theme.of(
                                                                      context)
                                                                  .colorScheme
                                                                  .primary,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          5))),
                                                      const SizedBox(height: 5),
                                                      Text(
                                                          '${(row['index'] as int) + 1}',
                                                          style: theme.textTheme
                                                              .labelSmall),
                                                    ])),
                                          )),
                                      ]))))),
                  if (selectedTrendIndex != null &&
                      selectedTrendIndex! < skillTrend.length)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('الشريحة ${selectedTrendIndex! + 1}: '
                            '${skillTrend[selectedTrendIndex!]['answers']} إجابة، '
                            '${skillTrend[selectedTrendIndex!]['correct']} صحيحة، '
                            '${skillTrend[selectedTrendIndex!]['incorrect']} خاطئة')),
                  if (selectedTrendIndex != null &&
                      selectedTrendIndex! < skillTrend.length) ...[
                    TextButton.icon(
                        onPressed: () => setState(
                            () => showTrendEvidence = !showTrendEvidence),
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: Text(showTrendEvidence
                            ? 'إخفاء الأدلة'
                            : 'عرض أدلة الشريحة')),
                    if (showTrendEvidence)
                      for (final evidence
                          in (skillTrend[selectedTrendIndex!]['events'] as List)
                              .take(30))
                        ListTile(
                            dense: true,
                            title: Text(
                                'السؤال: ${evidence['questionId']} • المهارة: ${evidence['skillId']}'),
                            subtitle: Text(
                                'المحاولة: ${evidence['attemptId']} • ${evidence['completedAt']}'),
                            trailing: Icon(evidence['correct'] == true
                                ? Icons.check_circle_outline
                                : Icons.cancel_outlined)),
                    if (showTrendEvidence &&
                        (skillTrend[selectedTrendIndex!]['events'] as List)
                                .length >
                            30)
                      const Text(
                          'تظهر أول 30 إجابة فقط؛ التقرير يحتفظ بالإجماليات.'),
                  ],
                  TextButton(
                      onPressed: () => setState(() {
                            selectedSkillId = null;
                            selectedTrendIndex = null;
                          }),
                      child: const Text('عرض جميع المهارات')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'تقرير أدلة الأداء المؤسسي الموحد',
                icon: Icons.fact_check_outlined,
                subtitle:
                    'تجميع قابل للتصدير مع كشف اختلافات المصادر وحدود الاستنتاج'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  HorizonFlow(spacing: 12, runSpacing: 8, children: [
                    _summaryMetric('الأدلة المفحوصة',
                        '${enterpriseReport['questionEvidenceChecked']}'),
                    _summaryMetric('روابط البنك السليمة',
                        '${enterpriseReport['questionEvidenceLinked']}'),
                    _summaryMetric('إجابات الاتجاه',
                        '${enterpriseReport['trendAnswers']}'),
                    _summaryMetric('ملاحظات سلامة المصدر',
                        '${(enterpriseReport['issues'] as Map).length}'),
                  ]),
                  Text(enterpriseReport['limitations'].toString(),
                      style: theme.textTheme.bodySmall),
                  if (enterpriseReport['consistentTrendTotals'] != true)
                    const Text(
                        'تنبيه: مجموع الإجابات لا يطابق الصحيحة والخاطئة'),
                  FilledButton.icon(
                      icon: const Icon(Icons.file_download_outlined),
                      label: const Text('تصدير التقرير الموحد CSV'),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final csv =
                              PerformanceEnterpriseReport.csv(enterpriseReport);
                          final path = await FilePicker.platform.saveFile(
                            dialogTitle: 'حفظ التقرير المؤسسي الموحد',
                            fileName: 'performance_enterprise_report.csv',
                            bytes: Uint8List.fromList(utf8.encode(csv)),
                          );
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ التقرير الموحد')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر حفظ التقرير: ${describeError(e)}')));
                        }
                      }),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'ربط المهارات بالمنهج وخطة المراجعة',
                icon: Icons.account_tree_outlined,
                subtitle:
                    'مطابقة معرّف المهارة مع عقدة كفاءة موثقة؛ لا يتم تخمين العلاقات'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  HorizonFlow(spacing: 12, runSpacing: 8, children: [
                    _summaryMetric(
                        'مهارات مرتبطة', '${skillGuidance['linked']}'),
                    _summaryMetric(
                        'غير مرتبطة', '${skillGuidance['unlinked']}'),
                    _summaryMetric(
                        'معرّفات ملتبسة', '${skillGuidance['ambiguous']}'),
                    _summaryMetric(
                        'تحتاج مراجعة', '${skillGuidance['review']}'),
                    _summaryMetric('متطلبات غير محلولة',
                        '${skillGuidance['unresolvedPrerequisites']}'),
                  ]),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('ترتيب المقارنة حسب أقل دقة'),
                    value: sortSkillsByAccuracy,
                    onChanged: (value) =>
                        setState(() => sortSkillsByAccuracy = value),
                  ),
                  for (final skill in guidedSkills.take(20))
                    Card(
                        child: InkWell(
                      onTap: () => setState(() => selectedSkillId =
                          selectedSkillId == skill['skillId']
                              ? null
                              : skill['skillId'].toString()),
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${skill['title']} • ${skill['answers']} إجابة',
                                    style: theme.textTheme.titleSmall),
                                const SizedBox(height: 6),
                                LinearProgressIndicator(
                                    value:
                                        ((skill['accuracy'] as num).toDouble() /
                                                100)
                                            .clamp(0.0, 1.0)),
                                const SizedBox(height: 5),
                                Text(
                                    'الدقة ${(skill['accuracy'] as num).toStringAsFixed(1)}% • ${skill['reason']}'),
                                if (selectedSkillId == skill['skillId']) ...[
                                  const SizedBox(height: 8),
                                  Text(skill['linked'] == true
                                      ? 'ربط موثق بعقدة كفاءة'
                                      : 'غير مرتبط بكفاءة موثقة'),
                                  Text(
                                      'أخطاء: ${skill['incorrect']} • المتطلبات السابقة المعروفة: ${(skill['prerequisites'] as List).join('، ')}'),
                                  if ((skill['unresolvedPrerequisites']
                                          as int) >
                                      0)
                                    Text(
                                        'متطلبات سابقة غير قابلة للتحقق: ${skill['unresolvedPrerequisites']}'),
                                ],
                              ])),
                    )),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final csv =
                              PerformanceSkillGuidance.csv(skillGuidance);
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'تقرير ربط المهارات بالمنهج',
                              fileName: 'performance_skill_guidance.csv',
                              bytes: Uint8List.fromList(utf8.encode(csv)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ تقرير ربط المهارات')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر تصدير التقرير: ${describeError(e)}')));
                        }
                      },
                      icon: const Icon(Icons.file_download_outlined),
                      label: const Text('تصدير المطابقة وخطة المراجعة CSV')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'المهارات والأخطاء المتكررة',
                icon: Icons.psychology_alt_outlined,
                subtitle:
                    'أدلة موثقة من إجابات الاختبارات الموضوعية؛ لا يُستنتج ربط المهارات من أسماء المواد'),
            HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  HorizonFlow(spacing: 16, runSpacing: 8, children: [
                    _summaryMetric(
                        'محاولات موثقة', '${skillEvidence['attempts']}'),
                    _summaryMetric(
                        'إجابات مفحوصة', '${skillEvidence['questions']}'),
                    _summaryMetric(
                        'إجابات خاطئة', '${skillEvidence['wrongAnswers']}'),
                    _summaryMetric(
                        'دون معرّف مهارة', '${skillEvidence['missingSkill']}'),
                    _summaryMetric('أدلة غير صالحة',
                        '${skillEvidence['invalidEvidence']}'),
                  ]),
                  if (skillEvidence['subjectLimited'] == true)
                    const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                            'لا تحفظ أدلة السؤال معرّف المادة؛ لذلك لا تُنسب المهارات إلى مادة مختارة تخمينًا. اختر كل المواد لعرض الأدلة الموثقة.')),
                  if (skillRows.isEmpty)
                    const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                            'لا تتوفر إجابات مرتبطة بمعرّفات مهارات موثوقة لهذه الفترة.')),
                  const SizedBox(height: 8),
                  for (final skill in skillRows.take(15))
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                            onTap: () => setState(() => selectedSkillId =
                                selectedSkillId == skill['skillId']
                                    ? null
                                    : skill['skillId'].toString()),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      'مهارة ${skill['skillId']} • ${skill['answers']} إجابة • ${skill['incorrect']} خطأ'),
                                  const SizedBox(height: 4),
                                  LinearProgressIndicator(
                                      value:
                                          (skill['accuracy'] as double) / 100),
                                  if (selectedSkillId == skill['skillId'])
                                    Padding(
                                        padding: const EdgeInsets.only(top: 5),
                                        child: Text(
                                            'الدقة: ${(skill['accuracy'] as double).toStringAsFixed(1)}% • '
                                            '${skill['enoughEvidence'] == true ? '4 إجابات أو أكثر' : 'بيانات محدودة'} • '
                                            'تغير النصفين: ${skill['changePoints'] == null ? 'غير متاح' : (skill['changePoints'] as double).toStringAsFixed(1)} نقطة')),
                                ]))),
                  const SizedBox(height: 8),
                  Text('الأسئلة ذات الأخطاء المتكررة',
                      style: theme.textTheme.titleMedium),
                  if (repeatedErrors.isEmpty)
                    const HorizonInlineEmpty(
                        'لا توجد أسئلة موثقة أُخطئ فيها مرتين أو أكثر.'),
                  for (final error in repeatedErrors.take(12))
                    ListTile(
                        dense: true,
                        title: Text('سؤال ${error['questionId']}'),
                        subtitle: Text(
                            'مهارة ${error['skillId']} • أخطاء ${error['incorrect']} من ${error['attempts']} إجابات')),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final csv = PerformanceSkillEvidence.csv(
                              skillEvidence, windowStart, windowEnd);
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle: 'تقرير المهارات والأخطاء',
                              fileName: 'performance_skill_evidence.csv',
                              bytes: Uint8List.fromList(utf8.encode(csv)),
                              type: FileType.custom,
                              allowedExtensions: ['csv']);
                          if (path != null) {
                            messenger.showSnackBar(const SnackBar(
                                content: Text('تم حفظ تقرير المهارات')));
                          }
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(
                              content: Text(
                                  'تعذر حفظ التقرير: ${describeError(e)}')));
                        }
                      },
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تصدير المهارات والأخطاء CSV')),
                ])),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'إجراءات مقترحة',
                icon: Icons.tips_and_updates_outlined,
                subtitle:
                    'اقتراحات تفسيرية من البيانات المحلية، وليست تقييمًا آليًا للإتقان'),
            for (final item in recommendations)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonNotice(
                      icon: Icons.lightbulb_outline,
                      title: item['title']!,
                      body: item['detail']!)),
            const SizedBox(height: 12),
            HorizonSectionHeader(
                title: 'المؤشرات',
                icon: Icons.insights_outlined,
                subtitle:
                    'الحالية: $durationLabel؛ والسابقة: المدة نفسها قبل بدايتها'),
            if (showTasks)
              _indicator(
                  'tasks',
                  'إنجازات المهام',
                  counts['tasks']!,
                  counts['previousTasks']!,
                  'مهام سُجّل إنجازها، ويُحسب كل إنجاز بوقت تسجيله. المهام لا تحمل مادة، فتظهر عند اختيار كل المواد فقط.'),
            if (showLessons)
              _indicator(
                  'lessons',
                  'الدروس المكتملة',
                  counts['lessons']!,
                  counts['previousLessons']!,
                  'دروس حالتها مكتمل في سجل التقدم، ويُحسب كل درس بوقت إكماله المسجل.'),
            if (showAssessments)
              _indicator(
                  'assessments',
                  'التقييمات المسجلة',
                  counts['assessments']!,
                  counts['previousAssessments']!,
                  'تقييمات ذاتية محفوظة، ولا تُعد إتقاناً مؤكداً.'),
            if (showTasks)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonListRow(
                      leading: const Icon(Icons.flag_outlined),
                      title: const Text('المخطط مقابل المنجز'),
                      subtitle: const Text(
                          'مهام مجدولة في الفترة، وما أُنجز منها بحالته الحالية.'),
                      trailing: Text(
                          '${counts['achieved']} / ${counts['planned']}',
                          style: theme.textTheme.titleLarge))),
            if (showAssessments)
              _indicator(
                  'objective',
                  'التقييمات الموضوعية',
                  counts['objective']!,
                  counts['previousObjective']!,
                  'تصحيح تلقائي من الاختبارات الموضوعية، ويُفصل عن التقييم الذاتي.'),
            if (showAssessments)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonListRow(
                      leading: const Icon(Icons.percent),
                      title: const Text('متوسط نسب التقييمات الذاتية'),
                      subtitle: Text(medianAverage
                          ? 'وسيط نسب التقييمات المسجلة في الفترة، أي القيمة الوسطى، ولا تتأثر بالنتائج الشاذة.'
                          : 'متوسط نسب التقييمات المسجلة في الفترة، كل تقييم له وزن متساوٍ.'),
                      trailing: Text(average == null ? '—' : '$average%',
                          style: theme.textTheme.titleLarge))),
            if (average != null && average < warnBelow)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HorizonNotice(
                      icon: Icons.warning_amber_rounded,
                      title: 'المتوسط دون العتبة',
                      body:
                          'المتوسط $average% أقل من عتبة التحذير $warnBelow%.')),
            if (subject == 'all' && track == 'all') ...[
              const SizedBox(height: 8),
              const HorizonSectionHeader(
                  title: 'نسبة إنجاز المواد',
                  icon: Icons.donut_large_outlined,
                  subtitle:
                      'الدروس المكتملة من إجمالي دروس كل مادة، بالحالة الحالية لا بالفترة'),
              for (final row in PerformanceIndicators.subjectCompletion(
                      nodes: nodes, progress: progress)
                  .where((r) => (r['total'] as int) > 0))
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: HorizonPanel(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          Row(children: [
                            Expanded(
                                child: Text(row['subject'] as String,
                                    style: theme.textTheme.titleMedium)),
                            Text(
                                '${row['done']} من ${row['total']} • ${row['percent']}%'),
                          ]),
                          const SizedBox(height: 6),
                          if (chart == 'donut')
                            Center(
                                child: SizedBox(
                                    width: 64,
                                    height: 64,
                                    child: CustomPaint(
                                        painter: _DonutPainter(
                                            (row['done'] as int) /
                                                (row['total'] as int),
                                            theme.colorScheme.primary,
                                            theme.colorScheme
                                                .surfaceContainerHighest))))
                          else
                            LinearProgressIndicator(
                                value: (row['done'] as int) /
                                    (row['total'] as int)),
                        ]))),
            ],
            const SizedBox(height: 12),
            const HorizonSectionHeader(
                title: 'مقارنة المواد والمسارات',
                icon: Icons.compare_outlined,
                subtitle:
                    'إنجازات الفترة المحددة مقارنة بالفترة السابقة المساوية لها؛ الأرقام نشاط وليست درجة إتقان'),
            if (subject == 'all') ...[
              Text('حسب المادة', style: theme.textTheme.titleMedium),
              for (final row in PerformanceComparison.compareSubjects(
                  nodes: nodes,
                  progress: progress,
                  assessments: assessments,
                  end: now,
                  duration: selectedDuration,
                  track: track))
                _comparisonRow(row),
            ],
            if (track == 'all') ...[
              Text('حسب المسار', style: theme.textTheme.titleMedium),
              for (final row in PerformanceComparison.compareTracks(
                  nodes: nodes,
                  progress: progress,
                  assessments: assessments,
                  end: now,
                  duration: selectedDuration,
                  subject: subject))
                _comparisonRow(row),
            ],
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: _exportReport,
                  icon: const Icon(Icons.save_alt_outlined),
                  label: const Text('تقرير نصي')),
              OutlinedButton.icon(
                  onPressed: _exportCsv,
                  icon: const Icon(Icons.table_chart_outlined),
                  label: const Text('تصدير المقارنات CSV')),
            ]),
            if (showTasks && subject == 'all' && track == 'all') ...[
              const HorizonSectionHeader(
                  title: 'الاتجاه اليومي للمهام',
                  icon: Icons.show_chart,
                  subtitle:
                      '12 شريحة زمنية متساوية تغطي الفترة المخصصة بدقة، بما فيها الساعات والدقائق'),
              HorizonPanel(child: _trend(theme, daily, firstDay, today)),
            ],
            const SizedBox(height: 10),
            const HorizonNotice(
                icon: Icons.info_outline,
                title: 'طريقة الحساب',
                body:
                    'كل المؤشرات تُحسب من السجلات المحلية في هذا الجهاز بتوقيتها المسجل. '
                    'الفترة الحالية نافذة متحركة أو نطاق مخصص بالتاريخ والساعة، والسابقة بالمدة نفسها قبلها. '
                    'المادة تُحدد من مخطط التعلم للدروس، ومن تفصيل التقييم للتقييمات. لا تُعرض أرقام تجريبية.'),
          ]),
    );
  }
}

/// Connected points for the daily trend; the tallest day sets the scale.
class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color);

  final List<int> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final peak = values.reduce((a, b) => a > b ? a : b);
    final step = values.length == 1 ? 0.0 : size.width / (values.length - 1);
    Offset point(int i) {
      final y = peak == 0
          ? size.height - 2
          : size.height - 4 - (size.height - 8) * values[i] / peak;
      return Offset(i * step, y);
    }

    final line = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 1; i < values.length; i++) {
      line.lineTo(point(i).dx, point(i).dy);
    }
    canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
    final dot = Paint()..color = color;
    for (var i = 0; i < values.length; i++) {
      canvas.drawCircle(point(i), 3, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.values != values || old.color != color;
}

/// Ring showing a fraction of completion; the track shows the rest.
class _DonutPainter extends CustomPainter {
  _DonutPainter(this.fraction, this.color, this.track);

  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.16;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
        rect,
        0,
        2 * math.pi,
        false,
        Paint()
          ..color = track
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke);
    canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * fraction.clamp(0.0, 1.0).toDouble(),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}
