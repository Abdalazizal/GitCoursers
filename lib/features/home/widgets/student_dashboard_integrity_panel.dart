import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/horizon_flow.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';

/// Read-only cross-tool status with actions delegated to the host dashboard.
class StudentDashboardIntegrityPanel extends StatelessWidget {
  const StudentDashboardIntegrityPanel(
      {super.key,
      required this.metrics,
      required this.onFocus,
      required this.onRefresh});
  final Map<String, int> metrics;
  final VoidCallback onFocus;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final issues = (metrics['brokenLinks'] ?? 0) +
        (metrics['invalidGoals'] ?? 0) +
        (metrics['invalidJourneys'] ?? 0) +
        (metrics['invalidFocus'] ?? 0) +
        (metrics['invalidSessions'] ?? 0);
    final values = <(String, String, IconData)>[
      ('الأهداف النشطة', '${metrics['activeGoals'] ?? 0}', Icons.flag_outlined),
      ('الرحلات', '${metrics['journeys'] ?? 0}', Icons.route_outlined),
      (
        'خطوات الرحلات',
        '${metrics['journeyStepsDone'] ?? 0} / ${metrics['journeyStepsTotal'] ?? 0}',
        Icons.checklist_rounded
      ),
      (
        'الجلسات القادمة',
        '${metrics['upcomingSessions'] ?? 0}',
        Icons.event_available_outlined
      ),
      (
        'الجلسات الفائتة',
        '${metrics['pastSessions'] ?? 0}',
        Icons.event_busy_outlined
      ),
      (
        'تركيز مسجل',
        '${Duration(seconds: metrics['focusSeconds'] ?? 0).inMinutes} دقيقة',
        Icons.timer_outlined
      ),
    ];
    return HorizonPanel(
        child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ترابط أدوات الدراسة',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 5),
        const Text(
            'ملخص من السجلات المحلية؛ لا يتضمن مزامنة سحابية أو إشعارات تم التحقق من وصولها.'),
        const SizedBox(height: 12),
        HorizonFlow(spacing: 10, runSpacing: 10, children: [
          for (final value in values)
            HorizonInfoChip(
                avatar: Icon(value.$3, size: 18),
                label: Text('${value.$1}: ${value.$2}')),
        ]),
        if (issues > 0)
          Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                  'تنبيه سلامة البيانات: $issues مشكلة محتملة في السجلات والارتباطات. لا تُعدّل البيانات تلقائيًا.',
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 10),
        HorizonFlow(spacing: 8, children: [
          OutlinedButton.icon(
              onPressed: onFocus,
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('استوديو التركيز')),
          TextButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('تحديث المؤشرات')),
        ]),
      ]),
    ));
  }
}
