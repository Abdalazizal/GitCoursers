import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../core/learning/study_duration.dart';

/// Timed, responsive presentation for saved study-plan entries. StudyPlan
/// currently persists date + duration (not clock start): no fictional clock
/// times are shown. Opening/creating uses the existing study-plan editor.
class HomeTodayTimeline extends StatelessWidget {
  const HomeTodayTimeline(
      {super.key,
      required this.tasks,
      required this.onManage,
      this.overdue = 0});
  final List<Map<String, dynamic>> tasks;
  final VoidCallback onManage;
  final int overdue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final done = tasks.where((row) => row['done'] == true).length;
    final ratio = tasks.isEmpty ? 0.0 : done / tasks.length;
    return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: AcademyDesignMetrics.scaled(context, 22),
            border: Border.all(color: colors.primary.withValues(alpha: .17)),
            boxShadow: [
              BoxShadow(
                  color: colors.primary.withValues(alpha: .07),
                  blurRadius: 15,
                  offset: const Offset(0, 5))
            ]),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.event_note_rounded, color: colors.primary),
            const SizedBox(width: 9),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('خطة اليوم',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w900)),
                  Text(
                      tasks.isEmpty
                          ? 'ابدأ بإضافة مهمة إلى خطتك'
                          : '$done من ${tasks.length} مهام مكتملة',
                      style: Theme.of(context).textTheme.bodySmall),
                ])),
            IconButton(
                tooltip: 'إدارة خطة اليوم',
                onPressed: onManage,
                icon: const Icon(Icons.tune_rounded)),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
              borderRadius: AcademyDesignMetrics.scaled(context, 9),
              child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 8,
                  backgroundColor: colors.primary.withValues(alpha: .12))),
          if (overdue > 0)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('$overdue مهام متأخرة تحتاج مراجعة',
                    style: TextStyle(color: colors.error))),
          const SizedBox(height: 8),
          if (tasks.isEmpty)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 26),
                child: Column(children: [
                  Icon(Icons.calendar_today_outlined,
                      color: colors.primary, size: 33),
                  const SizedBox(height: 8),
                  const Text('لا توجد مهام لهذا اليوم'),
                  const SizedBox(height: 3),
                  const Text('اضغط لإضافة مهمة حقيقية، ثم ستظهر هنا.',
                      textAlign: TextAlign.center),
                ])),
          for (var i = 0; i < tasks.length && i < 5; i++)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: InkWell(
                    onTap: onManage,
                    borderRadius: AcademyDesignMetrics.scaled(context, 12),
                    child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: .06),
                            borderRadius:
                                AcademyDesignMetrics.scaled(context, 12)),
                        child: Row(children: [
                          Icon(
                              tasks[i]['done'] == true
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              color: tasks[i]['done'] == true
                                  ? Colors.green
                                  : colors.primary,
                              size: 21),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Text(
                                  tasks[i]['title']?.toString() ?? 'مهمة',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis)),
                          const SizedBox(width: 8),
                          Text(
                              StudyDuration.label(
                                  StudyDuration.seconds(tasks[i])),
                              style: Theme.of(context).textTheme.labelSmall),
                        ])))),
          const SizedBox(height: 9),
          FilledButton.icon(
              onPressed: onManage,
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: const Text('إضافة أو تعديل مهمة')),
        ]));
  }
}
