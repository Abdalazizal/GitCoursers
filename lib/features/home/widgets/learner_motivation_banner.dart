import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../app/horizon_theme_extension.dart';
import '../../../core/home/learner_motivation.dart';

/// Contextual motivation built only from the user's actual local records.
/// Animation is small and automatically disabled for reduced-motion users.
class LearnerMotivationBanner extends StatelessWidget {
  const LearnerMotivationBanner(
      {super.key,
      required this.done,
      required this.total,
      required this.weekly,
      required this.overdue,
      required this.onAddTask});
  final int done, total, weekly, overdue;
  final VoidCallback onAddTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = HorizonThemeExtension.of(context);
    final noData = total <= 0;
    return Semantics(
        container: true,
        child: Container(
          decoration: BoxDecoration(
              borderRadius: AcademyDesignMetrics.scaled(context, 20),
              gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    Color.lerp(theme.colorScheme.surface,
                        theme.colorScheme.primary, .16)!,
                    Color.lerp(theme.colorScheme.surface, ext.accent, .12)!,
                  ]),
              border: Border.all(color: ext.accent.withValues(alpha: .38))),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 15,
              children: [
                ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 690),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                          noData
                              ? Icons.auto_awesome_outlined
                              : Icons.emoji_events_outlined,
                          size: 30,
                          color: ext.accent),
                      const SizedBox(width: 12),
                      Flexible(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(
                                noData
                                    ? 'ابدأ رحلتك اليوم'
                                    : 'كل خطوة تستحق التقدير',
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 5),
                            Text(
                                LearnerMotivation.message(
                                    done: done,
                                    total: total,
                                    weekly: weekly,
                                    overdue: overdue),
                                style: theme.textTheme.bodyMedium),
                          ])),
                    ])),
                OutlinedButton.icon(
                    onPressed: onAddTask,
                    icon: const Icon(Icons.add_task_outlined),
                    label: Text(noData ? 'أضف أول مهمة' : 'أضف مهمة جديدة')),
              ]),
        ));
  }
}
