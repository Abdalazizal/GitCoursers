import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';

/// One accessible, responsive entry point to operational learning tools.
class StudentDashboardOperationsPanel extends StatelessWidget {
  const StudentDashboardOperationsPanel(
      {super.key,
      required this.metrics,
      required this.onGoals,
      required this.onJourneys,
      required this.onCalendar,
      required this.onFocus,
      required this.onRefresh});
  final Map<String, int> metrics;
  final VoidCallback onGoals, onJourneys, onCalendar, onFocus, onRefresh;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tiles =
        <({IconData icon, String title, String detail, VoidCallback action})>[
      (
        icon: Icons.flag_rounded,
        title: 'الأهداف التعليمية',
        detail: '${metrics['activeGoals'] ?? 0} هدف نشط',
        action: onGoals
      ),
      (
        icon: Icons.route_rounded,
        title: 'الرحلات الدراسية',
        detail:
            '${metrics['openJourneys'] ?? 0} رحلة • ${metrics['remainingSteps'] ?? 0} خطوة متبقية',
        action: onJourneys
      ),
      (
        icon: Icons.calendar_month_rounded,
        title: 'التقويم والجلسات',
        detail:
            '${metrics['upcomingSessions'] ?? 0} قادمة • ${metrics['overdueSessions'] ?? 0} فائتة',
        action: onCalendar
      ),
      (
        icon: Icons.timer_rounded,
        title: 'استوديو التركيز',
        detail: '${metrics['focusMinutes'] ?? 0} دقيقة مسجلة',
        action: onFocus
      ),
    ];
    return HorizonPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.hub_rounded, color: scheme.primary),
        const SizedBox(width: 10),
        const Expanded(
            child: Text('مركز إدارة التعلم',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        IconButton(
            tooltip: 'تحديث البيانات',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded)),
      ]),
      const SizedBox(height: 5),
      Text(
          'إدارة أهدافك ورحلاتك وجلساتك من مكان واحد. يتم تحديث البيانات بعد العودة من كل أداة.',
          style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cardWidth = width >= 700
            ? (width - 24) / 3
            : width >= 440
                ? (width - 12) / 2
                : width;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final tile in tiles)
            SizedBox(
                width: cardWidth,
                child: Card(
                  child: InkWell(
                      borderRadius: AcademyDesignMetrics.scaled(context, 12),
                      onTap: tile.action,
                      child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            Icon(tile.icon, color: scheme.primary),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(tile.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text(tile.detail,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                ])),
                            const Icon(Icons.chevron_left_rounded),
                          ]))),
                )),
        ]);
      }),
      if ((metrics['invalidRecords'] ?? 0) > 0) ...[
        const SizedBox(height: 12),
        Text(
            'تنبيه: توجد ${metrics['invalidRecords']} سجلات تحتاج مراجعة. لم تُعدّل البيانات تلقائيًا.',
            style: TextStyle(color: scheme.error)),
      ],
    ]));
  }
}
