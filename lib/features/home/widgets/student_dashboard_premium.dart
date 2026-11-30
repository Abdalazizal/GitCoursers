import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/academy_card.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../app/horizon_theme_extension.dart';
import '../../../core/home/student_visual_settings.dart';

/// Reusable visual elements for the *real* learner dashboard. No demo figures
/// are generated here. The supplied callbacks always open existing screens.
class StudentDashboardHero extends StatelessWidget {
  const StudentDashboardHero(
      {super.key,
      required this.title,
      required this.message,
      required this.done,
      required this.total,
      required this.onStart,
      this.highlight});
  final String title, message;
  final int done, total;
  final VoidCallback onStart;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = HorizonThemeExtension.of(context);
    final highlightColor = highlight ?? ext.accent;
    final ink = Colors.white;
    final progress =
        total > 0 ? (done / total).clamp(0.0, 1.0).toDouble() : null;
    return LayoutBuilder(builder: (context, box) {
      final compact = box.maxWidth < 690;
      final reduced = MediaQuery.disableAnimationsOf(context);
      return Semantics(
          container: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 138),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                borderRadius: AcademyDesignMetrics.scaled(context, 24),
                gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      Color.lerp(const Color(0xFF07172B), ext.heroStart, .78)!,
                      Color.lerp(const Color(0xFF07172B),
                          theme.colorScheme.primary, .58)!,
                      Color.lerp(const Color(0xFF07172B), ext.heroEnd, .78)!,
                    ]),
                border:
                    Border.all(color: highlightColor.withValues(alpha: .62)),
                boxShadow: [
                  BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: .2),
                      blurRadius: 24,
                      offset: const Offset(0, 7))
                ]),
            child: Stack(children: [
              Positioned.fill(
                  child: IgnorePointer(
                      child: CustomPaint(
                          painter: _MountainMotif(color: highlightColor)))),
              Padding(
                  padding: EdgeInsets.all(compact ? 18 : 23),
                  child: Flex(
                      direction: compact ? Axis.vertical : Axis.horizontal,
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                            flex: 3,
                            fit: FlexFit.loose,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: (compact
                                              ? theme.textTheme.titleLarge
                                              : theme.textTheme.headlineSmall)
                                          ?.copyWith(
                                              color: ink,
                                              fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 6),
                                  Text(message,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                              color:
                                                  ink.withValues(alpha: .92))),
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                      onPressed: onStart,
                                      style: OutlinedButton.styleFrom(
                                          foregroundColor: ink,
                                          side: BorderSide(
                                              color:
                                                  ink.withValues(alpha: .65))),
                                      icon:
                                          const Icon(Icons.play_arrow_rounded),
                                      label: Text(total == 0
                                          ? 'ابدأ بأول مهمة'
                                          : 'واصل رحلتك')),
                                ])),
                        if (compact)
                          const SizedBox(height: 18)
                        else
                          const SizedBox(width: 18),
                        Flexible(
                            flex: 2,
                            fit: FlexFit.loose,
                            child: Container(
                                constraints: BoxConstraints(
                                    maxWidth: compact ? double.infinity : 290),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(
                                    color: const Color(0xFF001A32)
                                        .withValues(alpha: .52),
                                    borderRadius: AcademyDesignMetrics.scaled(
                                        context, 18),
                                    border: Border.all(
                                        color: ink.withValues(alpha: .36))),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('هدفك الحالي',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                  color: ink,
                                                  fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 6),
                                      Text(
                                          total == 0
                                              ? 'أضف مهامك ودروسك لبدء المتابعة'
                                              : '$done من $total عنصرًا مكتملًا',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(color: ink)),
                                      const SizedBox(height: 7),
                                      TweenAnimationBuilder<double>(
                                          tween: Tween(end: progress ?? 0),
                                          duration: reduced
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 340),
                                          builder: (ctx, value, _) => ClipRRect(
                                              borderRadius:
                                                  AcademyDesignMetrics.scaled(
                                                      context, 7),
                                              child: LinearProgressIndicator(
                                                  value: value,
                                                  backgroundColor:
                                                      ink.withValues(alpha: .2),
                                                  color: highlightColor,
                                                  minHeight: 10))),
                                      const SizedBox(height: 5),
                                      Text(
                                          progress == null
                                              ? '—  لا توجد بيانات بعد'
                                              : '${(progress * 100).round()}٪ من العناصر المسجلة',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(color: ink)),
                                    ]))),
                      ])),
            ]),
          ));
    });
  }
}

/// Purely decorative, vector-only mountain motif similar in spirit to the
/// supplied reference. Its numbers are canvas coordinates, not study metrics.
class _MountainMotif extends CustomPainter {
  const _MountainMotif({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * .53;
    final peak = Offset(cx, size.height * .24);
    final left = Offset(size.width * .30, size.height);
    final right = Offset(size.width * .77, size.height);
    final silhouette = Path()
      ..moveTo(left.dx, left.dy)
      ..lineTo(peak.dx, peak.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
    canvas.drawPath(
        silhouette,
        Paint()
          ..shader = LinearGradient(colors: [
            color.withValues(alpha: .07),
            const Color(0xFF4AF3F7).withValues(alpha: .38),
            const Color(0xFF092F79).withValues(alpha: .29),
          ]).createShader(
              Rect.fromLTWH(size.width * .3, 0, size.width * .5, size.height)));
    final snow = Path()
      ..moveTo(peak.dx, peak.dy)
      ..lineTo(peak.dx - size.width * .034, peak.dy + size.height * .22)
      ..lineTo(peak.dx - size.width * .004, peak.dy + size.height * .13)
      ..lineTo(peak.dx + size.width * .025, peak.dy + size.height * .24)
      ..lineTo(peak.dx + size.width * .038, peak.dy + size.height * .18)
      ..close();
    canvas.drawPath(snow, Paint()..color = Colors.white.withValues(alpha: .75));
    final flag = Paint()..color = const Color(0xFFFFCE67);
    canvas.drawLine(
        peak,
        peak.translate(0, -18),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2);
    canvas.drawPath(
        Path()
          ..moveTo(cx, peak.dy - 18)
          ..lineTo(cx + 19, peak.dy - 13)
          ..lineTo(cx, peak.dy - 7)
          ..close(),
        flag);
    for (var i = 0; i < 3; i++) {
      final path = Path();
      for (var x = 0.0; x <= size.width; x += 6) {
        final y = size.height * (.83 + i * .1) +
            math.sin((x / size.width) * math.pi * 2 + i) * 10;
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = color.withValues(alpha: .25 - i * .05)
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _MountainMotif old) => old.color != color;
}

class StudentMetric {
  const StudentMetric(this.title, this.value, this.icon, this.color,
      {this.onTap, this.description});
  final String title, value;
  final IconData icon;
  final Color color;
  final String? description;
  final VoidCallback? onTap;
}

class StudentMetricStrip extends StatelessWidget {
  const StudentMetricStrip(
      {super.key,
      required this.metrics,
      this.density = 'comfortable',
      this.accent = 'ocean'});
  final List<StudentMetric> metrics;
  final String density, accent;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final minCard = density == 'compact'
            ? 142.0
            : density == 'balanced'
                ? 164.0
                : 188.0;
        final widthMin = minCard * (scale >= 1.5 ? 1.4 : 1);
        const space = 10.0;
        final columns =
            ((box.maxWidth + space) / (widthMin + space)).floor().clamp(1, 5);
        final width = (box.maxWidth - (columns - 1) * space) / columns;
        return Wrap(spacing: space, runSpacing: space, children: [
          for (final item in metrics)
            SizedBox(
                width: width,
                child: _StudentMetricTile(
                    metric: item,
                    compact: density == 'compact',
                    accent: accent)),
        ]);
      });
}

class _StudentMetricTile extends StatefulWidget {
  const _StudentMetricTile(
      {required this.metric, required this.compact, required this.accent});
  final StudentMetric metric;
  final bool compact;
  final String accent;
  @override
  State<_StudentMetricTile> createState() => _StudentMetricTileState();
}

class _StudentMetricTileState extends State<_StudentMetricTile> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final item = widget.metric;
    final selected = widget.accent == 'emerald'
        ? Colors.teal
        : widget.accent == 'violet'
            ? Colors.deepPurple
            : Colors.blue;
    final color = Color.lerp(item.color, selected, .22)!;
    final theme = Theme.of(context);
    final disable = MediaQuery.disableAnimationsOf(context);
    return Tooltip(
        message: item.description ?? item.title,
        child: MouseRegion(
            onEnter: (_) => setState(() => hovered = true),
            onExit: (_) => setState(() => hovered = false),
            child: Semantics(
                button: item.onTap != null,
                label: '${item.title}: ${item.value}',
                child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                        borderRadius: AcademyDesignMetrics.scaled(context, 17),
                        onTap: item.onTap,
                        child: AnimatedContainer(
                            duration: disable
                                ? Duration.zero
                                : const Duration(milliseconds: 170),
                            transform: Matrix4.translationValues(
                                0, hovered ? -3 : 0, 0),
                            padding: EdgeInsets.all(widget.compact ? 11 : 15),
                            constraints: BoxConstraints(
                                minHeight: widget.compact ? 86 : 104),
                            decoration: BoxDecoration(
                              borderRadius:
                                  AcademyDesignMetrics.scaled(context, 17),
                              gradient: LinearGradient(
                                  begin: Alignment.topRight,
                                  end: Alignment.bottomLeft,
                                  colors: [
                                    Color.lerp(
                                        theme.colorScheme.surface, color, .13)!,
                                    theme.colorScheme.surface,
                                  ]),
                              border: Border.all(
                                  color: color.withValues(
                                      alpha: hovered ? .8 : .38),
                                  width: hovered ? 1.5 : 1),
                              boxShadow: [
                                BoxShadow(
                                    color: color.withValues(
                                        alpha: hovered ? .16 : .07),
                                    blurRadius: hovered ? 21 : 10,
                                    offset: Offset(0, hovered ? 8 : 3))
                              ],
                            ),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Icon(item.icon, color: color, size: 23),
                                    const SizedBox(width: 7),
                                    Expanded(
                                        child: Text(item.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w800)))
                                  ]),
                                  const SizedBox(height: 7),
                                  Text(item.value,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.w900)),
                                ])))))));
  }
}

class StudentQuickAccess extends StatelessWidget {
  const StudentQuickAccess(
      {super.key,
      required this.actions,
      required this.onCustomize,
      required this.visual});
  final List<
          ({String title, IconData icon, VoidCallback onTap, String tooltip})>
      actions;
  final VoidCallback onCustomize;
  final StudentVisualSettings visual;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final iconColor = visual.accent == 'emerald'
        ? Colors.teal
        : visual.accent == 'violet'
            ? Colors.deepPurple
            : scheme.primary;
    return AcademyCard(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(Icons.bolt_rounded, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text('وصول سريع',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w900))),
                    IconButton(
                        tooltip: 'تخصيص الاختصارات',
                        onPressed: onCustomize,
                        icon: const Icon(Icons.tune_rounded))
                  ]),
                  const SizedBox(height: 10),
                  LayoutBuilder(builder: (context, c) {
                    final cols = c.maxWidth >= 420 ? 3 : 2;
                    const gap = 9.0;
                    final w = (c.maxWidth - (cols - 1) * gap) / cols;
                    return Wrap(spacing: gap, runSpacing: gap, children: [
                      for (final action in actions)
                        SizedBox(
                            width: w,
                            child: _StudentShortcutTile(
                                title: action.title,
                                icon: action.icon,
                                tooltip: action.tooltip,
                                onTap: action.onTap,
                                color: iconColor,
                                compact: visual.density == 'compact')),
                    ]);
                  }),
                ])));
  }
}

/// Hover/focus effect without rebuilding a whole sidebar.
class _StudentShortcutTile extends StatefulWidget {
  const _StudentShortcutTile(
      {required this.title,
      required this.icon,
      required this.tooltip,
      required this.onTap,
      required this.color,
      required this.compact});
  final String title, tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final Color color;
  final bool compact;
  @override
  State<_StudentShortcutTile> createState() => _StudentShortcutTileState();
}

class _StudentShortcutTileState extends State<_StudentShortcutTile> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
            onEnter: (_) => setState(() => hovered = true),
            onExit: (_) => setState(() => hovered = false),
            child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onTap,
                  borderRadius: AcademyDesignMetrics.scaled(context, 14),
                  child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      transform:
                          Matrix4.translationValues(0, hovered ? -3 : 0, 0),
                      padding: EdgeInsets.symmetric(
                          horizontal: 8, vertical: widget.compact ? 12 : 17),
                      decoration: BoxDecoration(
                          borderRadius:
                              AcademyDesignMetrics.scaled(context, 14),
                          gradient: LinearGradient(colors: [
                            widget.color
                                .withValues(alpha: hovered ? .18 : .095),
                            scheme.surface,
                          ]),
                          border: Border.all(
                              color: widget.color
                                  .withValues(alpha: hovered ? .7 : .22)),
                          boxShadow: hovered
                              ? [
                                  BoxShadow(
                                      color:
                                          widget.color.withValues(alpha: .14),
                                      blurRadius: 14,
                                      offset: const Offset(0, 6))
                                ]
                              : null),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(widget.icon, color: widget.color, size: 27),
                        const SizedBox(height: 7),
                        Text(widget.title,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(fontWeight: FontWeight.bold)),
                      ])),
                ))));
  }
}
