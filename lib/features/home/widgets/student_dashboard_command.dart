import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../core/home/student_dashboard_brief.dart';

/// Actionable, responsive student command panel; all counts come from real tasks.
class StudentDashboardCommand extends StatelessWidget {
  const StudentDashboardCommand(
      {super.key,
      required this.brief,
      required this.onNewTask,
      required this.onUrgent,
      required this.onPlan,
      required this.onRefresh,
      required this.refreshing});
  final Map<String, int> brief;
  final VoidCallback onNewTask, onUrgent, onPlan, onRefresh;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget count(String label, String value, IconData icon) => Semantics(
        label: '$label: $value',
        child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: .48),
                borderRadius: AcademyDesignMetrics.scaled(context, 16),
                border: Border.all(color: colors.outlineVariant)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: colors.primary),
              const SizedBox(width: 8),
              Flexible(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge),
                    Text(label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium),
                  ])),
            ])));
    return HorizonPanel(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.space_dashboard_rounded, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                    child: Text('مركز قرارات اليوم',
                        style: Theme.of(context).textTheme.titleLarge)),
                IconButton(
                    tooltip: 'تحديث السجلات المحلية',
                    onPressed: refreshing ? null : onRefresh,
                    icon: const Icon(Icons.refresh_rounded)),
              ]),
              const SizedBox(height: 8),
              Text(StudentDashboardBrief.recommendation(brief)),
              const SizedBox(height: 14),
              HorizonFlow(spacing: 10, runSpacing: 10, children: [
                count('متأخرة', '${brief['overdue'] ?? 0}',
                    Icons.event_busy_outlined),
                count(
                    'اليوم', '${brief['dueToday'] ?? 0}', Icons.today_outlined),
                count('خلال 7 أيام', '${brief['nextSevenDays'] ?? 0}',
                    Icons.date_range_outlined),
                count('عالية الأولوية', '${brief['urgent'] ?? 0}',
                    Icons.priority_high_rounded),
              ]),
              if ((brief['invalidDates'] ?? 0) > 0) ...[
                const SizedBox(height: 10),
                Text(
                    'تنبيه: ${brief['invalidDates']} مهمة غير مكتملة بتاريخ غير صالح',
                    style: TextStyle(color: colors.error)),
              ],
              const SizedBox(height: 14),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    onPressed: onNewTask,
                    icon: const Icon(Icons.add_task),
                    label: const Text('مهمة جديدة')),
                OutlinedButton.icon(
                    onPressed: onUrgent,
                    icon: const Icon(Icons.warning_amber_rounded),
                    label: const Text('راجع العاجل')),
                OutlinedButton.icon(
                    onPressed: onPlan,
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: const Text('خطة اليوم')),
              ]),
            ])));
  }
}
