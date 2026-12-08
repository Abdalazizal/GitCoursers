import 'horizon_surfaces.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../horizon_theme_extension.dart';
import '../responsive_design.dart';

/// Chart entry: actual, user-supplied metric rather than generated demo data.
class ReferenceMetric {
  const ReferenceMetric(this.label, this.value);
  final String label;
  final int value;
}

class ReferenceTrendPoint {
  const ReferenceTrendPoint(this.label, this.value, {this.description});
  final String label;
  final double value;
  final String? description;
}

/// Adapts the three analytics cards in the reference pictures to mobile,
/// tablet and desktop widths. No source records or values are created here.
class ReferenceAnalyticsGrid extends StatelessWidget {
  const ReferenceAnalyticsGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, bounds) {
        if (children.isEmpty) return const SizedBox.shrink();
        final width = bounds.maxWidth;
        final columns = HorizonResponsiveDesign.analytics(width,
            textScale: MediaQuery.textScalerOf(context).scale(1));
        const spacing = 12.0;
        final itemWidth = (width - (columns - 1) * spacing) / columns;
        return Wrap(spacing: spacing, runSpacing: spacing, children: [
          for (final child in children)
            SizedBox(width: itemWidth, child: child),
        ]);
      });
}

class _ReferencePanel extends StatelessWidget {
  const _ReferencePanel(
      {required this.title,
      required this.subtitle,
      required this.icon,
      required this.child});
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = HorizonThemeExtension.of(context).accent;
    final surface = theme.cardTheme.color ?? theme.colorScheme.surface;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              Color.lerp(surface, theme.colorScheme.primary, .09)!,
              surface
            ]),
        border: Border.all(color: accent.withValues(alpha: .3)),
        boxShadow: [
          BoxShadow(
              color: accent.withValues(alpha: .08),
              blurRadius: 17,
              offset: const Offset(0, 6))
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: accent),
          const SizedBox(width: 8),
          Expanded(
              child: Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w900))),
        ]),
        const SizedBox(height: 4),
        Text(subtitle, style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        child,
      ]),
    );
  }
}

/// Selectable, accessible, source-backed distribution diagram. Tap legend rows
/// to filter another view; zero totals do not display misleading percentages.
class ReferenceDonutChart extends StatelessWidget {
  const ReferenceDonutChart(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.metrics,
      this.onSelect});
  final String title;
  final String subtitle;
  final List<ReferenceMetric> metrics;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final total =
        metrics.fold<int>(0, (sum, metric) => sum + math.max(0, metric.value));
    final scheme = Theme.of(context).colorScheme;
    final colors = [
      scheme.primary,
      scheme.tertiary,
      HorizonThemeExtension.of(context).accent,
      scheme.secondary
    ];
    return _ReferencePanel(
        title: title,
        subtitle: subtitle,
        icon: Icons.donut_large_rounded,
        child: total == 0
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: HorizonInlineEmpty('لا توجد بيانات للرسم بعد',
                    icon: Icons.insights_outlined))
            : Column(children: [
                SizedBox(
                    height: 128,
                    child: Center(
                        child: Semantics(
                      label:
                          '$title: الإجمالي $total، ${metrics.map((e) => '${e.label}: ${e.value}').join('، ')}',
                      child: SizedBox(
                          width: 128,
                          height: 128,
                          child: Stack(alignment: Alignment.center, children: [
                            CustomPaint(
                                size: const Size(126, 126),
                                painter: _DonutPainter(
                                    metrics: metrics
                                        .map((e) => math.max(0, e.value))
                                        .toList(),
                                    colors: colors,
                                    track: scheme.outlineVariant)),
                            ExcludeSemantics(
                                child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                  Text('$total',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.w900)),
                                  Text('إجمالي السجلات',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall),
                                ])),
                          ])),
                    ))),
                const SizedBox(height: 8),
                for (var i = 0; i < metrics.length; i++)
                  Semantics(
                    button: onSelect != null,
                    label:
                        '${metrics[i].label}: ${metrics[i].value}، ${(metrics[i].value * 100 / total).round()} بالمئة',
                    child: InkWell(
                        onTap: onSelect == null ? null : () => onSelect!(i),
                        borderRadius: BorderRadius.circular(9),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(children: [
                              Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                      color: colors[i % colors.length],
                                      shape: BoxShape.circle)),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Text(metrics[i].label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall)),
                              Text('${metrics[i].value}',
                                  style:
                                      Theme.of(context).textTheme.labelMedium),
                              const SizedBox(width: 8),
                              Text(
                                  '${(math.max(0, metrics[i].value) * 100 / total).round()}٪',
                                  style:
                                      Theme.of(context).textTheme.labelSmall),
                              if (onSelect != null)
                                const Icon(Icons.chevron_left_rounded,
                                    size: 17),
                            ]))),
                  ),
              ]));
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter(
      {required this.metrics, required this.colors, required this.track});
  final List<int> metrics;
  final List<Color> colors;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final total = metrics.fold<int>(0, (sum, value) => sum + value);
    final rect = Rect.fromLTWH(11, 11, size.width - 22, size.height - 22);
    canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2,
        false,
        Paint()
          ..color = track.withValues(alpha: .34)
          ..strokeWidth = 15
          ..style = PaintingStyle.stroke);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (var i = 0; i < metrics.length; i++) {
      final sweep = 2 * math.pi * metrics[i] / total;
      if (sweep > 0) {
        canvas.drawArc(
            rect,
            start,
            sweep,
            false,
            Paint()
              ..color = colors[i % colors.length]
              ..strokeWidth = 15
              ..strokeCap = StrokeCap.butt
              ..style = PaintingStyle.stroke);
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter previous) =>
      previous.track != track ||
      !_same(previous.metrics, metrics) ||
      !_same(previous.colors, colors);
}

bool _same<T>(List<T> one, List<T> two) {
  if (one.length != two.length) return false;
  for (var i = 0; i < one.length; i++) {
    if (one[i] != two[i]) return false;
  }
  return true;
}

/// Clickable bar chart; bars normalize to the largest input (rather than
/// changing the meaning of the underlying count or assessment percentage).
class ReferenceBarsChart extends StatelessWidget {
  const ReferenceBarsChart(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.metrics,
      this.onSelect});
  final String title;
  final String subtitle;
  final List<ReferenceMetric> metrics;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = [
      scheme.primary,
      scheme.tertiary,
      HorizonThemeExtension.of(context).accent,
      scheme.secondary
    ];
    final peak =
        metrics.fold<int>(0, (n, m) => math.max(n, math.max(0, m.value)));
    return _ReferencePanel(
        title: title,
        subtitle: subtitle,
        icon: Icons.bar_chart_rounded,
        child: peak == 0
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: HorizonInlineEmpty('لا توجد بيانات للرسم بعد',
                    icon: Icons.insights_outlined))
            : Column(children: [
                for (var i = 0; i < metrics.length; i++)
                  Semantics(
                    button: onSelect != null,
                    label: '${metrics[i].label}: ${metrics[i].value}',
                    child: InkWell(
                        onTap: onSelect == null ? null : () => onSelect!(i),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(children: [
                              SizedBox(
                                  width: 95,
                                  child: Text(metrics[i].label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall)),
                              const SizedBox(width: 9),
                              Expanded(
                                  child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: LinearProgressIndicator(
                                          value: math.max(0, metrics[i].value) /
                                              peak,
                                          minHeight: 13,
                                          color: colors[i % colors.length],
                                          backgroundColor:
                                              colors[i % colors.length]
                                                  .withValues(alpha: .1)))),
                              const SizedBox(width: 9),
                              SizedBox(
                                  width: 37,
                                  child: Text('${metrics[i].value}',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium)),
                              if (onSelect != null)
                                const Icon(Icons.chevron_left_rounded,
                                    size: 17),
                            ]))),
                  ),
              ]));
  }
}

/// Trend painter keeps gaps explicit and lets users inspect actual samples.
class ReferenceTrendChart extends StatefulWidget {
  const ReferenceTrendChart(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.points,
      this.onSelect});
  final String title;
  final String subtitle;
  final List<ReferenceTrendPoint> points;
  final ValueChanged<int>? onSelect;
  @override
  State<ReferenceTrendChart> createState() => _ReferenceTrendChartState();
}

class _ReferenceTrendChartState extends State<ReferenceTrendChart> {
  int? selection;

  @override
  void didUpdateWidget(covariant ReferenceTrendChart previous) {
    super.didUpdateWidget(previous);
    if (selection != null && selection! >= widget.points.length) {
      selection = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.primary;
    return _ReferencePanel(
        title: widget.title,
        subtitle: widget.subtitle,
        icon: Icons.show_chart_rounded,
        child: points.isEmpty
            ? const SizedBox(
                height: 142,
                child: Center(child: Text('لا توجد نقاط مؤرخة للرسم بعد')))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                    height: 127,
                    width: double.infinity,
                    child: CustomPaint(
                        painter: _LinePainter(
                            points: points.map((e) => e.value).toList(),
                            color: color,
                            grid: scheme.outlineVariant))),
                const SizedBox(height: 12),
                Wrap(spacing: 5, runSpacing: 5, children: [
                  for (var i = 0; i < points.length; i++)
                    ChoiceChip(
                        label: Text(
                            '${points[i].label}: ${points[i].value.round()}'),
                        selected: selection == i,
                        onSelected: (_) {
                          setState(() => selection = i);
                          widget.onSelect?.call(i);
                        }),
                ]),
                if (selection != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                          points[selection!].description ??
                              'القيمة المسجلة: ${points[selection!].value}',
                          style: Theme.of(context).textTheme.bodySmall)),
              ]));
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(
      {required this.points, required this.color, required this.grid});
  final List<double> points;
  final Color color;
  final Color grid;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || points.isEmpty) return;
    final values = [
      for (final p in points)
        if (p.isFinite) p
    ];
    if (values.isEmpty) return;
    final minimum = values.reduce(math.min);
    final maximum = values.reduce(math.max);
    final chart = Rect.fromLTWH(
        8, 8, math.max(0, size.width - 16), math.max(0, size.height - 16));
    for (var row = 0; row <= 3; row++) {
      final y = chart.top + chart.height * row / 3;
      canvas.drawLine(
          Offset(chart.left, y),
          Offset(chart.right, y),
          Paint()
            ..color = grid.withValues(alpha: .5)
            ..strokeWidth = 1);
    }
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = chart.left +
          chart.width * (points.length == 1 ? .5 : i / (points.length - 1));
      final ratio = maximum == minimum
          ? .5
          : ((points[i].isFinite ? points[i] : minimum) - minimum) /
              (maximum - minimum);
      final y = chart.bottom - ratio * chart.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      canvas.drawCircle(Offset(x, y), 4, Paint()..color = color);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.color != color || old.grid != grid || !_same(old.points, points);
}
