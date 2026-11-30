import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/academy_card.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../core/home/premium_dashboard_metrics.dart';

class StudentJourneyPanel extends StatelessWidget {
  const StudentJourneyPanel(
      {super.key,
      required this.metrics,
      required this.onLessons,
      required this.onTasks,
      required this.onAssessments,
      required this.showTrends,
      this.accent});
  final PremiumDashboardMetrics metrics;
  final VoidCallback onLessons, onTasks, onAssessments;
  final bool showTrends;
  final Color? accent;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final primary = accent ?? scheme.primary;
    final completed = metrics.lessonsDone + metrics.tasksDone;
    final total = metrics.lessons + metrics.tasks;
    final progress = total == 0 ? null : completed / total;
    return AcademyCard(
        child: Padding(
            padding: const EdgeInsets.all(17),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HorizonSectionHeader(
                      title: 'مؤشرات رحلتك التعليمية',
                      subtitle:
                          'تقدم حقيقي من الدروس والمهام والتقييمات المحفوظة',
                      icon: Icons.insights_outlined),
                  const SizedBox(height: 12),
                  LayoutBuilder(builder: (ctx, box) {
                    final compact = box.maxWidth < 700;
                    final donut = Semantics(
                        label: progress == null
                            ? 'التقدم: لا توجد بيانات'
                            : 'التقدم العام: ${(progress * 100).round()} بالمئة',
                        child: SizedBox(
                            width: 160,
                            height: 168,
                            child:
                                Stack(alignment: Alignment.center, children: [
                              SizedBox(
                                  width: 146,
                                  height: 146,
                                  child: TweenAnimationBuilder<double>(
                                      tween: Tween(end: progress ?? 0),
                                      duration: MediaQuery.disableAnimationsOf(
                                              context)
                                          ? Duration.zero
                                          : const Duration(milliseconds: 360),
                                      builder: (ctx, value, _) =>
                                          CircularProgressIndicator(
                                              value: value,
                                              strokeWidth: 14,
                                              strokeCap: StrokeCap.round,
                                              color: primary,
                                              backgroundColor: primary
                                                  .withValues(alpha: .13)))),
                              Column(mainAxisSize: MainAxisSize.min, children: [
                                Text(
                                    progress == null
                                        ? '—'
                                        : '${(progress * 100).round()}٪',
                                    style: theme.textTheme.headlineMedium
                                        ?.copyWith(
                                            fontWeight: FontWeight.w900)),
                                Text('التقدم العام',
                                    style: theme.textTheme.labelSmall),
                              ]),
                            ])));
                    final stats = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ProgressLink(
                              label: 'تقدم الدروس',
                              done: metrics.lessonsDone,
                              total: metrics.lessons,
                              icon: Icons.menu_book_outlined,
                              color: Color.lerp(Colors.teal, primary, .3)!,
                              onTap: onLessons),
                          const SizedBox(height: 11),
                          _ProgressLink(
                              label: 'إنجاز المهام',
                              done: metrics.tasksDone,
                              total: metrics.tasks,
                              icon: Icons.check_circle_outline,
                              color: Color.lerp(Colors.blue, primary, .3)!,
                              onTap: onTasks),
                          const SizedBox(height: 11),
                          InkWell(
                              onTap: onAssessments,
                              borderRadius:
                                  AcademyDesignMetrics.scaled(context, 13),
                              child: Padding(
                                  padding: const EdgeInsets.all(9),
                                  child: Row(children: [
                                    const Icon(Icons.quiz_outlined),
                                    const SizedBox(width: 9),
                                    const Expanded(
                                        child: Text('تقييمات مسجلة')),
                                    Text('${metrics.assessments}',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800)),
                                    const Icon(Icons.chevron_left),
                                  ]))),
                        ]);
                    if (compact) {
                      return Column(
                          children: [donut, const SizedBox(height: 8), stats]);
                    }
                    return Row(children: [
                      SizedBox(width: 175, child: donut),
                      const SizedBox(width: 25),
                      Expanded(child: stats)
                    ]);
                  }),
                  if (showTrends) ...[
                    const SizedBox(height: 14),
                    Text('توزيع المهام المنجزة خلال هذا الأسبوع',
                        style: theme.textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 9),
                    Row(children: [
                      for (final value in metrics.weeklyCompletions)
                        Expanded(
                            child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                child: Column(children: [
                                  Text('$value',
                                      style: theme.textTheme.labelSmall),
                                  const SizedBox(height: 5),
                                  ClipRRect(
                                      borderRadius: AcademyDesignMetrics.scaled(
                                          context, 6),
                                      child: LinearProgressIndicator(
                                          value: metrics.weeklyCompletions
                                                  .every((v) => v == 0)
                                              ? 0
                                              : value /
                                                  (metrics.weeklyCompletions
                                                      .reduce((a, b) =>
                                                          a > b ? a : b)),
                                          minHeight: 10,
                                          color: primary)),
                                ])))
                    ])
                  ],
                ])));
  }
}

class _ProgressLink extends StatelessWidget {
  const _ProgressLink(
      {required this.label,
      required this.done,
      required this.total,
      required this.icon,
      required this.color,
      required this.onTap});
  final String label;
  final int done, total;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        progress = total <= 0 ? null : done / total;
    return InkWell(
        onTap: onTap,
        borderRadius: AcademyDesignMetrics.scaled(context, 14),
        child: Padding(
            padding: const EdgeInsets.all(9),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(icon, color: color, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(label, style: theme.textTheme.labelLarge)),
                    Text(
                        progress == null ? '—' : '${(progress * 100).round()}٪',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 7),
                  ClipRRect(
                      borderRadius: AcademyDesignMetrics.scaled(context, 9),
                      child: LinearProgressIndicator(
                          value: progress ?? 0,
                          minHeight: 11,
                          color: color,
                          backgroundColor: color.withValues(alpha: .11))),
                  const SizedBox(height: 4),
                  Text('$done / $total', style: theme.textTheme.labelSmall),
                ])));
  }
}
