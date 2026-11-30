import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';

/// Display-only, accessible snapshot from validated, stored event rows.
/// No percentages are invented when the calendar has no records.
class CalendarInsightStrip extends StatelessWidget {
  const CalendarInsightStrip(
      {super.key,
      required this.upcoming,
      required this.overdue,
      required this.urgent,
      required this.finished,
      required this.onUpcoming,
      required this.onUrgent});
  final int upcoming, overdue, urgent, finished;
  final VoidCallback onUpcoming, onUrgent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = [
      (
        label: 'خلال 30 يومًا',
        count: upcoming,
        icon: Icons.event_available_outlined,
        color: theme.colorScheme.primary,
        action: onUpcoming
      ),
      (
        label: 'مواعيد منفردة متأخرة',
        count: overdue,
        icon: Icons.timer_off_outlined,
        color: theme.colorScheme.error,
        action: onUpcoming
      ),
      (
        label: 'عالية الأولوية',
        count: urgent,
        icon: Icons.flag_rounded,
        color: const Color(0xFFAC6B14),
        action: onUrgent
      ),
      (
        label: 'منجزة',
        count: finished,
        icon: Icons.verified_outlined,
        color: const Color(0xFF0D9888),
        action: onUpcoming
      ),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 900
          ? 4
          : constraints.maxWidth >= 510
              ? 2
              : 1;
      const gap = 10.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final item in data)
          SizedBox(
              width: width,
              child: Material(
                color: item.color.withValues(alpha: .07),
                borderRadius: AcademyDesignMetrics.scaled(context, 17),
                child: InkWell(
                  borderRadius: AcademyDesignMetrics.scaled(context, 17),
                  onTap: item.action,
                  child: Semantics(
                      button: true,
                      label: '${item.label}: ${item.count}',
                      child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 13, vertical: 13),
                          decoration: BoxDecoration(
                              border: Border.all(
                                  color: item.color.withValues(alpha: .22)),
                              borderRadius:
                                  AcademyDesignMetrics.scaled(context, 17)),
                          child: Row(children: [
                            Icon(item.icon, color: item.color),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Text(item.label,
                                    maxLines: 2,
                                    style: theme.textTheme.bodySmall)),
                            Text('${item.count}',
                                style: theme.textTheme.titleLarge?.copyWith(
                                    color: item.color,
                                    fontWeight: FontWeight.w900)),
                          ]))),
                ),
              )),
      ]);
    });
  }
}
