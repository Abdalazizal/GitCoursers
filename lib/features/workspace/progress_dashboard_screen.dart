import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/learning/assessment_engine.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/learning/spaced_review.dart';
import '../../core/learning/progress_dashboard.dart';
import '../../core/storage/local_store.dart';
import 'spaced_review_screen.dart';

import '../../core/errors/academy_error_text.dart';

class ProgressDashboardScreen extends StatefulWidget {
  const ProgressDashboardScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<ProgressDashboardScreen> createState() =>
      _ProgressDashboardScreenState();
}

class _ProgressDashboardScreenState extends State<ProgressDashboardScreen> {
  bool reviewsEnabled = true;
  bool deadlinesEnabled = true;
  String? error;
  @override
  void initState() {
    super.initState();
    try {
      final settings = widget.store.readRecords(ProgressDashboard.settingsKey);
      if (settings.isNotEmpty) {
        reviewsEnabled = settings.first['reviewsEnabled'] != false;
        deadlinesEnabled = settings.first['deadlinesEnabled'] != false;
      }
    } catch (_) {
      error = 'تعذر قراءة تفضيلات التنبيهات؛ تم استخدام الإعدادات الافتراضية.';
    }
  }

  /// Reload saved preferences and indicator data. Do not claim an external sync.
  void _refreshData() {
    try {
      final settings = widget.store.readRecords(ProgressDashboard.settingsKey);
      final history = widget.store.readRecords(AssessmentEngine.historyKey);
      final tasks = widget.store.readRecords('stage3_tasks');
      widget.store.readRecords('stage3_questions');
      widget.store.readRecords(SpacedReview.key);
      widget.store.readRecords('stage3_goals');
      if (!mounted) return;
      setState(() {
        error = null;
        if (settings.isNotEmpty) {
          reviewsEnabled = settings.first['reviewsEnabled'] != false;
          deadlinesEnabled = settings.first['deadlinesEnabled'] != false;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'تم تحديث البيانات المحلية: ${history.length} تقييم و${tasks.length} مهمة')));
    } catch (e) {
      if (!mounted) return;
      setState(() => error = 'فشل تحديث بيانات الأداء: ${describeError(e)}');
    }
  }

  Future<void> _save() async {
    try {
      await widget.store.writeRecords(ProgressDashboard.settingsKey, [
        {
          'reviewsEnabled': reviewsEnabled,
          'deadlinesEnabled': deadlinesEnabled,
        }
      ]);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر حفظ إعدادات التنبيهات.');
    }
  }

  List<Map<String, dynamic>> _read(String key) {
    try {
      return widget.store.readRecords(key);
    } catch (_) {
      error ??= 'تعذر قراءة بعض السجلات؛ لم يتم تعديل البيانات.';
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = _read(AssessmentEngine.historyKey);
    final questions = _read('stage3_questions');
    final states = _read(SpacedReview.key);
    final tasks = _read('stage3_tasks');
    final goals = _read('stage3_goals');
    final now = DateTime.now();
    final recent = ProgressDashboard.recentScores(history);
    final subjects = ProgressDashboard.subjectPerformance(history)
        .entries
        .toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final alerts = ProgressDashboard.alerts(
        questions: questions,
        states: states,
        tasks: tasks,
        goals: goals,
        now: now,
        reviewsEnabled: reviewsEnabled,
        deadlinesEnabled: deadlinesEnabled);
    return Scaffold(
      appBar:
          AcademyAppBar(title: const Text('لوحة الأداء والتنبيهات'), actions: [
        IconButton(
            tooltip: 'تحديث البيانات',
            onPressed: _refreshData,
            icon: const Icon(Icons.refresh)),
      ]),
      body: HorizonListView
          .children(padding: const EdgeInsets.all(16), children: [
        if (error != null)
          HorizonNotice(
              icon: Icons.warning_amber, title: error!, isError: true),
        Text('ملخص الأداء الدراسي',
            style: Theme.of(context).textTheme.headlineSmall),
        HorizonFlow(spacing: 8, children: [
          HorizonInfoChip(label: Text('الاختبارات: ${history.length}')),
          HorizonInfoChip(
              label: Text(
                  'مراجعات مستحقة: ${ProgressDashboard.dueCount(questions, states, now)}')),
          HorizonInfoChip(
              label: Text(
                  'المهام غير المنجزة: ${tasks.where((e) => e['done'] != true).length}')),
        ]),
        const SizedBox(height: 12),
        Text('التنبيهات داخل التطبيق',
            style: Theme.of(context).textTheme.titleLarge),
        SwitchListTile(
            title: const Text('تنبيهات المراجعات المستحقة'),
            value: reviewsEnabled,
            onChanged: (v) {
              setState(() => reviewsEnabled = v);
              _save();
            }),
        SwitchListTile(
            title: const Text('تنبيهات مواعيد المهام والأهداف'),
            value: deadlinesEnabled,
            onChanged: (v) {
              setState(() => deadlinesEnabled = v);
              _save();
            }),
        if (alerts.isEmpty)
          const HorizonListRow(
              leading: Icon(Icons.check_circle_outline),
              title: Text('لا توجد تنبيهات حالياً.')),
        for (final alert in alerts)
          HorizonListRow(
              leading: const Icon(Icons.notifications_active_outlined),
              title: Text(alert)),
        const Divider(),
        FilledButton.icon(
            onPressed: () async {
              await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => SpacedReviewScreen(store: widget.store)));
              if (mounted) setState(() {});
            },
            icon: const Icon(Icons.event_repeat),
            label: const Text('ابدأ المراجعة المستحقة')),
        const SizedBox(height: 14),
        Text('نتائج الاختبارات الأخيرة',
            style: Theme.of(context).textTheme.titleLarge),
        if (recent.isEmpty)
          const HorizonInlineEmpty(
              'لا توجد نتائج بعد. أكمل تقييماً لعرض التقدم.'),
        for (final entry in recent)
          HorizonListRow(
              leading: const Icon(Icons.assessment_outlined),
              title: Text(
                  'النتيجة: ${entry['percent']}% (${entry['correct']}/${entry['total']})'),
              subtitle: Text(entry['completedAt'].toString().split('T').first)),
        const Divider(),
        Text('الأداء حسب المادة (تقييم ذاتي)',
            style: Theme.of(context).textTheme.titleLarge),
        if (subjects.isEmpty)
          const Text('لم تتوفر بيانات كافية لتحديد المواد.'),
        for (final subject in subjects)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text('${subject.key}: ${subject.value}%')),
            LinearProgressIndicator(value: subject.value / 100),
          ]),
        const SizedBox(height: 24),
        const Text(
            'هذه تنبيهات داخل التطبيق فقط، وليست إشعارات نظام أو رسائل واتساب. نتائج التقييم تعتمد على تقدير الطالب لتذكره.'),
      ]),
    );
  }
}
