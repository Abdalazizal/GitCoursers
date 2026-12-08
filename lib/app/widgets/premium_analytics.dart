import 'horizon_surfaces.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../performance_profile.dart';
import '../../core/home/premium_dashboard_metrics.dart';
import '../horizon_theme_extension.dart';

/// Native Flutter components, not flattened screenshots. All figures in this
/// panel originate from PremiumDashboardMetrics and the current local store.
class PremiumLearningAnalytics extends StatelessWidget {
  const PremiumLearningAnalytics(
      {super.key,
      required this.data,
      this.onLessons,
      this.onTasks,
      this.onAssessments,
      this.onOverdue});
  final PremiumDashboardMetrics data;

  /// Optional read-only drill-downs into the source records; never write data.
  final VoidCallback? onLessons, onTasks, onAssessments, onOverdue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ext = HorizonThemeExtension.of(context);
    final gold = ext.accent;
    final teal = scheme.primary;
    return LayoutBuilder(builder: (context, size) {
      final width = size.maxWidth;
      final columns = width >= 1100
          ? 4
          : width >= 620
              ? 2
              : width >= 330
                  ? 2
                  : 1;
      final gap = width < 400 ? 8.0 : 12.0;
      final tile = (width - (columns - 1) * gap) / columns;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.insights_rounded, color: gold),
          const SizedBox(width: 10),
          Expanded(
              child: Text('مؤشرات رحلتك التعليمية',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900))),
          Tooltip(
              message: 'مؤشرات مشتقة من سجلات التعلم المحلية فقط',
              child: Icon(Icons.verified_outlined,
                  size: 20, color: scheme.onSurfaceVariant)),
        ]),
        const SizedBox(height: 6),
        Text('أرقام من بياناتك المحفوظة؛ لا تُستخدم نتائج تجريبية.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Wrap(spacing: gap, runSpacing: gap, children: [
          _Metric(
              width: tile,
              icon: Icons.menu_book_rounded,
              accent: gold,
              title: 'الدروس المكتملة',
              value: '${data.lessonsDone} / ${data.lessons}',
              onTap: onLessons),
          _Metric(
              width: tile,
              icon: Icons.task_alt_rounded,
              accent: teal,
              title: 'المهام المنجزة',
              value: '${data.tasksDone} / ${data.tasks}',
              onTap: onTasks),
          _Metric(
              width: tile,
              icon: Icons.fact_check_outlined,
              accent: scheme.tertiary,
              title: 'سجلات التقييم',
              value: '${data.assessments}',
              onTap: onAssessments),
          _Metric(
              width: tile,
              icon: Icons.schedule_rounded,
              accent: data.overdue > 0 ? scheme.error : teal,
              title: 'المهام المتأخرة',
              value: '${data.overdue}',
              onTap: onOverdue),
        ]),
        const SizedBox(height: 12),
        // Three distinct chart forms adapt to laptop, tablet and phone width.
        if (width >= 960)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: _ChartCard(
                    title: 'التقدم في الدروس',
                    subtitle: 'إكمال محلي، وليس درجة إتقان',
                    onTap: onLessons,
                    child: _Donut(
                        progress: data.lessonProgress,
                        color: teal,
                        label: 'الدروس'))),
            const SizedBox(width: 12),
            Expanded(
                flex: 2,
                child: _ChartCard(
                    title: 'إنجاز المهام هذا الأسبوع',
                    subtitle: 'أحداث الإكمال المؤرخة فقط',
                    onTap: onTasks,
                    child: _WeekLine(
                        values: data.weeklyCompletions, color: teal))),
            const SizedBox(width: 12),
            Expanded(
                child: _ChartCard(
                    title: 'مقارنة عدد العناصر',
                    subtitle: 'لا تُخلط هذه الأعداد مع نسبة النجاح',
                    onTap: onAssessments,
                    child: _CountBars(values: [
                      data.lessonsDone,
                      data.tasksDone,
                      data.assessments
                    ], colors: [
                      teal,
                      gold,
                      scheme.tertiary
                    ]))),
          ])
        else
          Column(children: [
            _ChartCard(
                title: 'إنجاز المهام هذا الأسبوع',
                subtitle: 'أحداث الإكمال المؤرخة فقط',
                onTap: onTasks,
                child: _WeekLine(values: data.weeklyCompletions, color: teal)),
            const SizedBox(height: 12),
            if (width >= 630)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: _ChartCard(
                        title: 'التقدم في الدروس',
                        subtitle: 'إكمال محلي',
                        onTap: onLessons,
                        child: _Donut(
                            progress: data.lessonProgress,
                            color: teal,
                            label: 'الدروس'))),
                const SizedBox(width: 10),
                Expanded(
                    child: _ChartCard(
                        title: 'مقارنة العناصر',
                        subtitle: 'قيم فعلية',
                        onTap: onAssessments,
                        child: _CountBars(values: [
                          data.lessonsDone,
                          data.tasksDone,
                          data.assessments
                        ], colors: [
                          teal,
                          gold,
                          scheme.tertiary
                        ]))),
              ])
            else ...[
              _ChartCard(
                  title: 'التقدم في الدروس',
                  subtitle: 'إكمال محلي',
                  onTap: onLessons,
                  child: _Donut(
                      progress: data.lessonProgress,
                      color: teal,
                      label: 'الدروس')),
              const SizedBox(height: 12),
              _ChartCard(
                  title: 'مقارنة العناصر',
                  subtitle: 'قيم فعلية',
                  onTap: onAssessments,
                  child: _CountBars(values: [
                    data.lessonsDone,
                    data.tasksDone,
                    data.assessments
                  ], colors: [
                    teal,
                    gold,
                    scheme.tertiary
                  ])),
            ],
          ]),
      ]);
    });
  }
}

class _Metric extends StatelessWidget {
  const _Metric(
      {required this.width,
      required this.icon,
      required this.accent,
      required this.title,
      required this.value,
      this.onTap});
  final double width;
  final IconData icon;
  final Color accent;
  final String title;
  final String value;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(21),
      child: Container(
          width: width,
          constraints: const BoxConstraints(minHeight: 91),
          padding: const EdgeInsets.all(13),
          decoration: _panelDecoration(context, accent),
          child: Row(children: [
            Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                    color: accent.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: accent, size: 22)),
            const SizedBox(width: 8),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(value,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900))),
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall),
                ])),
          ])));
}

BoxDecoration _panelDecoration(BuildContext context, Color accent) {
  final theme = Theme.of(context);
  final base = theme.cardTheme.color ?? theme.colorScheme.surface;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(21),
    gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          Color.lerp(
              base, accent, theme.brightness == Brightness.dark ? .16 : .07)!,
          base
        ]),
    border: Border.all(color: accent.withValues(alpha: .30)),
    boxShadow: PerformanceScope.of(context).useLargeShadows
        ? [
            BoxShadow(
                color: accent.withValues(alpha: .08),
                blurRadius: 20,
                offset: const Offset(0, 8))
          ]
        : const [],
  );
}

class _ChartCard extends StatelessWidget {
  const _ChartCard(
      {required this.title,
      required this.subtitle,
      required this.child,
      this.onTap});
  final String title, subtitle;
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(21),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: _panelDecoration(context, scheme.primary),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text(subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 12),
            // An empty chart keeps a short row instead of a tall blank box
            // (V6.207 phase 7).
            SizedBox(
                height: _isEmptyChart(child) ? 64 : 148,
                width: double.infinity,
                child: child),
          ]),
        ));
  }
}

bool _isEmptyChart(Widget w) => switch (w) {
      _WeekLine(:final values) => values.isEmpty || values.every((v) => v == 0),
      _CountBars(:final values) => values.every((v) => v == 0),
      _Donut(:final progress) => progress == null,
      _ => false,
    };

class _Donut extends StatelessWidget {
  const _Donut(
      {required this.progress, required this.color, required this.label});
  final double? progress;
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) {
    final value = progress;
    if (value == null) {
      return Semantics(
          label: '$label: لا توجد بيانات بعد',
          child: const ExcludeSemantics(
              child: Center(child: HorizonInlineEmpty('لا توجد بيانات'))));
    }
    return Semantics(
        label: '$label: ${(value * 100).round()} بالمئة مكتملة',
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(
              width: 126,
              height: 126,
              child: CustomPaint(
                  painter: _RingPainter(
                      value: value,
                      color: color,
                      track: Theme.of(context).colorScheme.outlineVariant))),
          ExcludeSemantics(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${(value * 100).round()}٪',
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w900)),
            Text('إكمال الدروس',
                style: Theme.of(context).textTheme.labelSmall,
                textAlign: TextAlign.center),
          ])),
        ]));
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(
      {required this.value, required this.color, required this.track});
  final double value;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(10, 10, size.width - 20, size.height - 20);
    final paint = Paint()
      ..color = track.withValues(alpha: .55)
      ..strokeWidth = 13
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, paint);
    paint.color = color;
    if (value > 0) {
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value.clamp(0.0, 1.0),
          false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      value != old.value || color != old.color || track != old.track;
}

class _WeekLine extends StatelessWidget {
  const _WeekLine({required this.values, required this.color});
  final List<int> values;
  final Color color;
  @override
  Widget build(BuildContext context) {
    if (values.isEmpty || values.every((v) => v == 0)) {
      return const Center(
          child: HorizonInlineEmpty('لا توجد مهام أُكملت خلال هذا الأسبوع'));
    }
    return Semantics(
        label: 'المهام المكتملة من الإثنين إلى الأحد: ${values.join('، ')}',
        child: ExcludeSemantics(
            child: Column(children: [
          Expanded(
              child: CustomPaint(
                  size: const Size(double.infinity, 108),
                  painter: _LinePainter(
                      values: values,
                      color: color,
                      grid: Theme.of(context).colorScheme.outlineVariant))),
          const SizedBox(height: 7),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final day in const ['إث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'])
              Text(day, style: Theme.of(context).textTheme.labelSmall)
          ]),
        ])));
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(
      {required this.values,
      required this.color,
      required this.grid,
      this.fixedMax});
  final List<int> values;
  final Color color, grid;
  final int? fixedMax;
  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final chart = Rect.fromLTWH(10, 10, math.max(0.0, size.width - 20),
        math.max(0.0, size.height - 20));
    final peak = fixedMax ?? values.reduce(math.max).clamp(1, 1000000000);
    for (var i = 0; i <= 3; i++) {
      final y = chart.top + chart.height * i / 3;
      canvas.drawLine(
          Offset(chart.left, y),
          Offset(chart.right, y),
          Paint()
            ..color = grid.withValues(alpha: .4)
            ..strokeWidth = 1);
    }
    final path = Path();
    final base = Path();
    for (var i = 0; i < values.length; i++) {
      final x = chart.left +
          chart.width * (values.length == 1 ? .5 : i / (values.length - 1));
      final y = chart.bottom - (values[i] / peak) * chart.height;
      if (i == 0) {
        path.moveTo(x, y);
        base.moveTo(x, chart.bottom);
        base.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        base.lineTo(x, y);
      }
    }
    base.lineTo(chart.right, chart.bottom);
    base.close();
    canvas.drawPath(
        base,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: .32),
              color.withValues(alpha: .02)
            ],
          ).createShader(chart));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round);
    for (var i = 0; i < values.length; i++) {
      final x = chart.left +
          chart.width * (values.length == 1 ? .5 : i / (values.length - 1));
      final y = chart.bottom - (values[i] / peak) * chart.height;
      canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = color);
      canvas.drawCircle(Offset(x, y), 1.6, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      color != old.color ||
      grid != old.grid ||
      fixedMax != old.fixedMax ||
      !_equals(values, old.values);
}

bool _equals(List<int> left, List<int> right) =>
    left.length == right.length &&
    List.generate(left.length, (i) => left[i] == right[i]).every((ok) => ok);

class _CountBars extends StatelessWidget {
  const _CountBars({required this.values, required this.colors});
  final List<int> values;
  final List<Color> colors;
  @override
  Widget build(BuildContext context) {
    if (values.every((v) => v == 0)) {
      return const Center(child: HorizonInlineEmpty('لا توجد سجلات بعد'));
    }
    const labels = ['الدروس', 'المهام', 'التقييم'];
    final maxValue = values.fold<int>(1, (m, v) => v > m ? v : m);
    return Semantics(
        label: List.generate(values.length, (i) => '${labels[i]}: ${values[i]}')
            .join('، '),
        child: ExcludeSemantics(
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text('${values[i]}',
                            style: Theme.of(context).textTheme.labelSmall),
                        const SizedBox(height: 4),
                        Container(
                            height: math.max(5.0, 72.0 * values[i] / maxValue),
                            decoration: BoxDecoration(
                                gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      colors[i],
                                      colors[i].withValues(alpha: .37)
                                    ]),
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6)))),
                        const SizedBox(height: 6),
                        FittedBox(
                            child: Text(labels[i],
                                style: Theme.of(context).textTheme.labelSmall)),
                      ])),
            )
        ])));
  }
}

/// Assessment statistics specifically for graded multiple-choice attempts.
/// Unlike general learning metrics, every point refers to a corrected result.
class PremiumQuizAnalytics extends StatelessWidget {
  const PremiumQuizAnalytics(
      {super.key,
      required this.questionCount,
      required this.attempts,
      this.onAttemptSelected,
      this.recent = 12,
      this.compact = false});
  final int questionCount;
  final List<Map<String, dynamic>> attempts;
  final ValueChanged<Map<String, dynamic>>? onAttemptSelected;
  final int recent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ext = HorizonThemeExtension.of(context);
    // Use the real chronological attempt objects as the chart's source.
    // Keep the exact row for drill-down instead of correlating by a rounded
    // score (different attempts can share the same percentage).
    final scored = <(Map<String, dynamic>, int)>[];
    for (final entry in attempts.reversed) {
      final raw = entry['percent'];
      final number =
          raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
      if (number != null && number.isFinite && number >= 0 && number <= 100) {
        scored.add((entry, number.round()));
      }
    }
    // The all-history option remains selectable, but a display cap avoids
    // thousands of chips/paint points freezing a small phone. Counts/averages
    // still use the full valid history.
    final displayLimit = recent == 0 ? 120 : recent;
    final filtered = scored.length <= displayLimit
        ? scored
        : scored.sublist(scored.length - displayLimit);
    final visibleScores = [for (final entry in filtered) entry.$2];
    final lastPercent = scored.isEmpty ? null : scored.last.$2;
    final average = scored.isEmpty
        ? null
        : scored.fold<double>(0, (sum, row) => sum + row.$2) / scored.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.fact_check_outlined, color: ext.accent),
        const SizedBox(width: 10),
        Expanded(
            child: Text('ملخص الاختبارات المصححة',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w900))),
      ]),
      const SizedBox(height: 6),
      Text('المخطط يعرض محاولاتك المصححة المحفوظة على هذا الجهاز فقط.',
          style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, size) {
        final gap = 9.0;
        final columns = compact || size.maxWidth < 440
            ? 1
            : size.maxWidth < 790
                ? 2
                : 3;
        final itemWidth = (size.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          _Metric(
              width: itemWidth,
              icon: Icons.library_books_outlined,
              accent: scheme.primary,
              title: 'الأسئلة النشطة',
              value: '$questionCount'),
          _Metric(
              width: itemWidth,
              icon: Icons.assignment_turned_in_outlined,
              accent: ext.accent,
              title: 'المحاولات',
              value: '${attempts.length}'),
          _Metric(
              width: itemWidth,
              icon: Icons.stars_outlined,
              accent: scheme.tertiary,
              title: 'آخر نتيجة',
              value: lastPercent == null ? '—' : '$lastPercent٪'),
        ]);
      }),
      const SizedBox(height: 12),
      _ChartCard(
        title: 'تطور النتائج عبر آخر المحاولات',
        subtitle: average == null
            ? 'لا توجد نتائج بعد'
            : 'متوسط النتائج المسجلة: ${average.toStringAsFixed(1)}٪',
        child: filtered.isEmpty
            ? const Center(child: Text('أكمل اختبارًا أولًا لعرض المنحنى'))
            : Semantics(
                label: 'النتائج بالترتيب الزمني: ${visibleScores.join('، ')}',
                child: CustomPaint(
                    size: const Size(double.infinity, 148),
                    painter: _LinePainter(
                        values: visibleScores,
                        color: scheme.primary,
                        grid: scheme.outlineVariant,
                        fixedMax: 100))),
      ),
      if (filtered.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(
            recent == 0 && scored.length > 120
                ? 'تُعرض آخر 120 محاولة للحفاظ على الأداء؛ اختر محاولة لعرض تفاصيلها:'
                : 'اختر محاولة لعرض نتيجتها وأخطائها:',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var index = 0; index < filtered.length; index++)
            ActionChip(
              tooltip: 'عرض محاولة بنسبة ${filtered[index].$2} بالمئة',
              avatar: Icon(Icons.open_in_new_rounded,
                  size: 17, color: scheme.primary),
              label:
                  Text('محاولة ${scored.length - filtered.length + index + 1}: '
                      '${filtered[index].$2}٪'),
              onPressed: onAttemptSelected == null
                  ? null
                  : () => onAttemptSelected!(filtered[index].$1),
            ),
        ]),
      ],
    ]);
  }
}
