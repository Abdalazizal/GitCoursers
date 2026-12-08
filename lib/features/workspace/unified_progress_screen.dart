import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_ui_kit.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'dart:typed_data';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/learning/study_reports.dart';
import '../../core/learning/performance_trends.dart';
import '../../core/learning/assessment_engine.dart';
import '../../core/learning/spaced_review.dart';
import '../../core/learning/study_planner.dart';
import '../../core/learning/unified_progress.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

class UnifiedProgressScreen extends StatefulWidget {
  const UnifiedProgressScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<UnifiedProgressScreen> createState() => _UnifiedProgressScreenState();
}

class _UnifiedProgressScreenState extends State<UnifiedProgressScreen> {
  List<Map<String, dynamic>> _read(String key) {
    try {
      return widget.store.readRecords(key);
    } catch (_) {
      return [];
    }
  }

  bool _monthly = false;

  /// Re-read all report dependencies and confirm the result to the user.
  void _refreshReport() {
    try {
      final sessions = widget.store.readRecords(StudyPlanner.sessionsKey);
      final history = widget.store.readRecords(AssessmentEngine.historyKey);
      widget.store.readRecords('stage3_questions');
      widget.store.readRecords(SpacedReview.key);
      widget.store.readRecords('stage3_goals');
      widget.store.readRecords(LessonProgress.key);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'تحديث التقرير: ${sessions.length} جلسة و${history.length} تقييم')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر تحديث التقرير: ${describeError(error)}')));
    }
  }

  Future<void> _exportCsv(String content) async {
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ التقرير الدراسي',
        fileName: 'study_report.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        bytes: Uint8List.fromList(utf8.encode(content)),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              path == null ? 'تم إلغاء الحفظ' : 'تم طلب حفظ التقرير: $path')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر تصدير التقرير: ${describeError(error)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = UnifiedProgress.summarize(
      sessions: _read(StudyPlanner.sessionsKey),
      history: _read(AssessmentEngine.historyKey),
      questions: _read('stage3_questions'),
      reviewStates: _read(SpacedReview.key),
      goals: _read('stage3_goals'),
      now: DateTime.now(),
      lessonProgress: _read(LessonProgress.key),
    );
    final now = DateTime.now();
    final from = _monthly
        ? DateTime(now.year, now.month, 1)
        : DateTime(now.year, now.month, now.day - 6);
    final until = _monthly
        ? DateTime(now.year, now.month + 1, 0, 23, 59, 59)
        : DateTime(now.year, now.month, now.day, 23, 59, 59);
    final calendar =
        StudyReports.calendar(_read(StudyPlanner.sessionsKey), from, until);
    final history = _read(AssessmentEngine.historyKey);
    final periodHistory = PerformanceTrends.within(history, from, until);
    final periodAverage = PerformanceTrends.average(periodHistory);
    final periodSubjects = PerformanceTrends.subjects(periodHistory);
    final trends = PerformanceTrends.buckets(history, now, monthly: _monthly);
    final average = data['averageScore'] as double?;
    final subjects = data['subjectPerformance'] as Map<String, int>;
    final recommendations = data['recommendations'] as List<String>;
    return Scaffold(
      appBar:
          AcademyAppBar(title: const Text('التقارير وتحليل الأداء'), actions: [
        IconButton(
            tooltip: 'تحديث',
            onPressed: _refreshReport,
            icon: const Icon(Icons.refresh)),
      ]),
      body: HorizonListView
          .children(padding: const EdgeInsets.all(16), children: [
        const AcademySectionHeader(
            title: 'نظرة عامة على تقدمك',
            subtitle: 'الجلسات والتقييمات والأهداف من بياناتك المحفوظة',
            icon: Icons.insights_outlined),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('آخر 7 أيام')),
              ButtonSegment(value: true, label: Text('الشهر الحالي')),
            ],
            selected: {
              _monthly
            },
            onSelectionChanged: (value) =>
                setState(() => _monthly = value.first)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _exportCsv(StudyReports.csv(
            from: from,
            until: until,
            calendar: calendar,
            dueReviews: data['dueReviews'] as int,
            pendingGoals: data['pendingGoals'] as int,
            averageScore: periodAverage,
          )),
          icon: const Icon(Icons.download_outlined),
          label: const Text('تصدير التقرير CSV'),
        ),
        HorizonFlow(spacing: 8, runSpacing: 8, children: [
          HorizonInfoChip(
              label:
                  Text('جلسات الفترة المكتملة: ${calendar['completed'] ?? 0}')),
          HorizonInfoChip(
              label:
                  Text('جلسات الفترة المتبقية: ${calendar['pending'] ?? 0}')),
          HorizonInfoChip(label: Text('مراجعات مستحقة: ${data['dueReviews']}')),
          HorizonInfoChip(label: Text('أهداف مفتوحة: ${data['pendingGoals']}')),
          HorizonInfoChip(
              label: Text(
                  'متوسط آخر الاختبارات: ${average == null ? 'لا توجد بيانات' : '${average.toStringAsFixed(1)}%'}')),
        ]),
        const Divider(height: 32),
        Text(
            _monthly
                ? 'إنجاز جلسات الشهر الحالي'
                : 'إنجاز الجلسات خلال آخر 7 أيام',
            style: Theme.of(context).textTheme.titleLarge),
        Text(
            'المجدولة: ${calendar['scheduled']} | المكتملة: ${calendar['completed']} | الملغاة: ${calendar['cancelled']}'),
        if ((calendar['scheduled'] ?? 0) > 0)
          LinearProgressIndicator(
              value: (calendar['completed'] ?? 0) / calendar['scheduled']!),
        const SizedBox(height: 20),
        Text('الأداء حسب المادة (تقييم ذاتي)',
            style: Theme.of(context).textTheme.titleLarge),
        if (subjects.isEmpty) const Text('لا تتوفر نتائج كافية بعد.'),
        for (final item in subjects.entries) ...[
          const SizedBox(height: 8),
          Text('${item.key}: ${item.value}%'),
          LinearProgressIndicator(value: item.value / 100),
        ],
        const Divider(height: 32),
        Text(
            'تطور التقييم الذاتي خلال ${_monthly ? 'الأشهر' : 'الأسابيع'} السابقة',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final bucket in trends) ...[
          Text(
              '${(bucket['from'] as DateTime).day}/${(bucket['from'] as DateTime).month}/${(bucket['from'] as DateTime).year} — ${bucket['count']} اختبارات — ${bucket['average'] == null ? 'لا توجد نتائج' : '${(bucket['average'] as double).toStringAsFixed(1)}%'}'),
          const SizedBox(height: 4),
          LinearProgressIndicator(
              value: bucket['average'] == null
                  ? 0
                  : ((bucket['average'] as double) / 100).clamp(0.0, 1.0)),
          const SizedBox(height: 10),
        ],
        Text('نتائج المواد خلال الفترة المختارة',
            style: Theme.of(context).textTheme.titleLarge),
        Text(
            'عدد الاختبارات: ${periodHistory.length} — المتوسط: ${periodAverage == null ? 'لا توجد نتائج' : '${periodAverage.toStringAsFixed(1)}%'}'),
        if (periodSubjects.isEmpty)
          const HorizonInlineEmpty('لا توجد بيانات مواد في الفترة المحددة.'),
        for (final item in periodSubjects.entries) ...[
          Text('${item.key}: ${item.value.toStringAsFixed(1)}%'),
          LinearProgressIndicator(value: (item.value / 100).clamp(0.0, 1.0)),
          const SizedBox(height: 8),
        ],
        const Divider(height: 32),
        Text('اقتراحات للمراجعة',
            style: Theme.of(context).textTheme.titleLarge),
        if (recommendations.isEmpty)
          const HorizonInlineEmpty(
              'لا توجد توصيات حالياً؛ تابع إضافة نتائجك ومراجعاتك.'),
        for (final recommendation in recommendations)
          HorizonListRow(
              leading: const Icon(Icons.tips_and_updates_outlined),
              title: Text(recommendation)),
        const SizedBox(height: 16),
        const Text(
            'تعتمد هذه المؤشرات على السجلات المحلية والتقييم الذاتي. لا تمثل تشخيصاً لمستوى التعلم، وتشمل الجلسات الفردية المكتملة والمتكررة المسجلة. متوسط الاختبارات في ملخص الأعلى يعتمد على آخر النتائج، بينما تحليل الفترة وتصدير CSV يستخدمان اختبارات الفترة المحددة.'),
      ]),
    );
  }
}
