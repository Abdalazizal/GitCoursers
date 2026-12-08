import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/academy_card.dart';
import '../../../app/widgets/academy_premium_menu.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../core/home/dashboard_period.dart';
import '../../../core/storage/local_store.dart';

import '../../../core/errors/academy_error_text.dart';

/// Interactive read-only statistics from recorded activity.
/// Week, month and custom period all use the same verified source.
class StudentPeriodInsights extends StatefulWidget {
  const StudentPeriodInsights(
      {super.key,
      required this.events,
      required this.store,
      this.accent,
      this.initialChart = 'bars'});
  final List<Map<String, String>> events;
  final LocalStore store;
  final Color? accent;
  final String initialChart;
  @override
  State<StudentPeriodInsights> createState() => _StudentPeriodInsightsState();
}

class _StudentPeriodInsightsState extends State<StudentPeriodInsights> {
  static const _prefsKey = 'student_period_selection_v399';
  DashboardPeriodMode mode = DashboardPeriodMode.week;
  int offset = 0;
  DateTimeRange? custom;
  String kind = 'all';
  String chart = 'bars';
  DashboardPeriodBucket? selected;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    chart = widget.initialChart == 'line' ? 'line' : 'bars';
    try {
      final raw = widget.store.read(_prefsKey);
      if (raw != null) {
        final value = jsonDecode(raw);
        if (value is Map) {
          mode = switch (value['mode']) {
            'month' => DashboardPeriodMode.month,
            'custom' => DashboardPeriodMode.custom,
            _ => DashboardPeriodMode.week,
          };
          offset = value['offset'] is int
              ? (value['offset'] as int).clamp(0, 52)
              : 0;
          kind = const ['all', 'task', 'lesson', 'assessment']
                  .contains(value['kind'])
              ? value['kind'] as String
              : 'all';
          chart = value['chart'] == 'line' ? 'line' : 'bars';
          final first = DateTime.tryParse(value['first']?.toString() ?? '');
          final last = DateTime.tryParse(value['last']?.toString() ?? '');
          if (first != null &&
              last != null &&
              !last.isBefore(first) &&
              last.difference(first).inDays <= 365) {
            custom = DateTimeRange(start: first, end: last);
          } else if (mode == DashboardPeriodMode.custom) {
            mode = DashboardPeriodMode.week;
          }
        }
      }
    } catch (_) {} // Invalid optional preferences never hide real activity.
  }

  @override
  void didUpdateWidget(covariant StudentPeriodInsights oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialChart != widget.initialChart) {
      chart = widget.initialChart == 'line' ? 'line' : 'bars';
    }
  }

  DashboardPeriod get period => switch (mode) {
        DashboardPeriodMode.week =>
          DashboardPeriod.week(DateTime.now(), offset: offset),
        DashboardPeriodMode.month =>
          DashboardPeriod.month(DateTime.now(), offset: offset),
        DashboardPeriodMode.custom => custom == null
            ? DashboardPeriod.week(DateTime.now())
            : DashboardPeriod.custom(custom!.start, custom!.end),
      };

  Future<void> _persist() async {
    try {
      await widget.store.write(
          _prefsKey,
          jsonEncode({
            'mode': mode.name,
            'offset': offset,
            'kind': kind,
            'chart': chart,
            'first': custom?.start.toIso8601String(),
            'last': custom?.end.toIso8601String(),
          }));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تعذر حفظ اختيار الفترة، لم تتغير أي نتائج.')));
      }
    }
  }

  void _update(void Function() change) {
    setState(() {
      change();
      selected = null;
    });
    _persist();
  }

  Future<void> _range() async {
    final today = DateTime.now();
    final choice = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(2101),
        initialDateRange: custom ??
            DateTimeRange(
                start: today.subtract(const Duration(days: 6)), end: today),
        helpText: 'حدد فترة الإنجازات (بحد أقصى 366 يوماً)');
    if (choice == null || !mounted) return;
    if (choice.end.difference(choice.start).inDays > 365) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اختر فترة لا تزيد على 366 يوماً.')));
      return;
    }
    _update(() {
      mode = DashboardPeriodMode.custom;
      custom = choice;
      offset = 0;
    });
  }

  String _day(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  String _label(DashboardPeriod window) => '${_day(window.start)} — '
      '${_day(window.end.subtract(const Duration(days: 1)))}';

  DashboardPeriod _comparison(DashboardPeriod window) =>
      mode == DashboardPeriodMode.month
          ? DashboardPeriod.month(DateTime.now(), offset: offset + 1)
          : window.previous;

  String _report(DashboardPeriod window) {
    final relevant =
        DashboardPeriodEvents.inWindow(widget.events, window, kind: kind);
    final prev = DashboardPeriodEvents.inWindow(
        widget.events, _comparison(window),
        kind: kind);
    final lines = <String>[];
    for (final event in relevant) {
      lines.add(
          '${event['at']} | ${event['kind']} | ${event['title']} | ${event['source']}');
    }
    return 'تقرير إنجازات أكاديمية الآفاق الذكية\nالفترة: ${_label(window)}\n'
        'نوع النشاط: $kind\nالإجمالي: ${relevant.length}\n'
        'الفترة السابقة: ${prev.length}\n\n${lines.join('\n')}';
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _report(period)));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم نسخ تقرير الفترة المحددة')));
    }
  }

  Future<void> _export() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final bytes = Uint8List.fromList(utf8.encode(_report(period)));
      final destination = await FilePicker.platform.saveFile(
          fileName:
              'student_activity_${period.start.year}_${period.start.month}.txt',
          dialogTitle: 'حفظ تقرير الفترة المحددة',
          bytes: bytes,
          type: FileType.custom,
          allowedExtensions: ['txt']);
      if (mounted && destination != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تم حفظ تقرير الفترة')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر حفظ التقرير: ${describeError(error)}')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _details(DashboardPeriodBucket bucket) async {
    setState(() => selected = bucket);
    final w = DashboardPeriod(start: bucket.start, end: bucket.end);
    final rows = DashboardPeriodEvents.inWindow(widget.events, w, kind: kind);
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * .82),
                child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(18),
                    children: [
                      HorizonSectionHeader(
                          title: 'أنشطة ${_label(w)}',
                          icon: Icons.history_rounded,
                          subtitle: '${rows.length} إنجاز مسجل بمصدر وتوقيت'),
                      if (rows.isEmpty)
                        const HorizonEmptyState(
                            icon: Icons.inbox_outlined,
                            title: 'لا توجد إنجازات مسجلة في هذه الفترة'),
                      for (final event in rows)
                        HorizonListRow(
                            leading: Icon(switch (event['kind']) {
                              'lesson' => Icons.menu_book_outlined,
                              'assessment' => Icons.quiz_outlined,
                              _ => Icons.check_circle_outline,
                            }),
                            title: Text(event['title'] ?? 'نشاط'),
                            subtitle:
                                Text('${event['source']} • ${event['at']}')),
                    ]))));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final accent = widget.accent ?? scheme.primary;
    final current = period;
    final buckets =
        DashboardPeriodEvents.buckets(widget.events, current, kind: kind);
    final total =
        DashboardPeriodEvents.inWindow(widget.events, current, kind: kind)
            .length;
    final previous = DashboardPeriodEvents.inWindow(
            widget.events, _comparison(current),
            kind: kind)
        .length;
    final highest = buckets.fold<int>(1, (v, e) => e.count > v ? e.count : v);
    final compact = MediaQuery.sizeOf(context).width < 620;
    final difference = total - previous;
    final differenceText = difference > 0 ? '+$difference' : '$difference';
    return AcademyCard(
        child: Padding(
            padding: EdgeInsets.all(compact ? 12 : 17),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HorizonSectionHeader(
                      title: mode == DashboardPeriodMode.week
                          ? 'إنجازات هذا الأسبوع'
                          : mode == DashboardPeriodMode.month
                              ? 'إنجازات هذا الشهر'
                              : 'إنجازات الفترة المختارة',
                      icon: Icons.emoji_events_outlined,
                      subtitle:
                          'تصفية ومقارنة الإنـجازات المسجلة من الدروس والمهام والتقييمات'),
                  const SizedBox(height: 10),
                  Wrap(
                      spacing: 7,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChoiceChip(
                            label: const Text('هذا الأسبوع'),
                            selected: mode == DashboardPeriodMode.week,
                            onSelected: (_) => _update(() {
                                  mode = DashboardPeriodMode.week;
                                  offset = 0;
                                })),
                        ChoiceChip(
                            label: const Text('هذا الشهر'),
                            selected: mode == DashboardPeriodMode.month,
                            onSelected: (_) => _update(() {
                                  mode = DashboardPeriodMode.month;
                                  offset = 0;
                                })),
                        OutlinedButton.icon(
                            onPressed: _range,
                            icon: const Icon(Icons.date_range_outlined),
                            label: const Text('فترة مخصصة')),
                        IconButton(
                            tooltip: 'الفترة السابقة',
                            onPressed: mode == DashboardPeriodMode.custom
                                ? null
                                : () => _update(
                                    () => offset = (offset + 1).clamp(0, 52)),
                            icon: const Icon(Icons.chevron_right_rounded)),
                        Text(_label(current),
                            style: theme.textTheme.labelSmall),
                        IconButton(
                            tooltip: 'الفترة التالية',
                            onPressed: mode == DashboardPeriodMode.custom ||
                                    offset == 0
                                ? null
                                : () => _update(() => offset--),
                            icon: const Icon(Icons.chevron_left_rounded)),
                        PopupMenuButton<String>(
                            constraints: const BoxConstraints(
                                minWidth: 210, maxWidth: 350, maxHeight: 430),
                            position: PopupMenuPosition.under,
                            tooltip: 'نوع النشاط',
                            initialValue: kind,
                            onSelected: (x) => _update(() => kind = x),
                            itemBuilder: (_) => [
                                  AcademyPremiumMenu.action<String>(
                                      'all',
                                      'كل الإنجازات',
                                      Icons.all_inclusive_rounded),
                                  AcademyPremiumMenu.action<String>(
                                      'task',
                                      'المهام المكتملة',
                                      Icons.task_alt_rounded),
                                  AcademyPremiumMenu.action<String>(
                                      'lesson',
                                      'الدروس المكتملة',
                                      Icons.menu_book_outlined),
                                  AcademyPremiumMenu.action<String>(
                                      'assessment',
                                      'التقييمات المسجلة',
                                      Icons.quiz_outlined),
                                ],
                            child: Chip(
                                avatar: const Icon(Icons.filter_alt_outlined,
                                    size: 16),
                                label: Text(switch (kind) {
                                  'task' => 'مهام',
                                  'lesson' => 'دروس',
                                  'assessment' => 'تقييمات',
                                  _ => 'الكل'
                                }))),
                        IconButton(
                            tooltip: chart == 'bars'
                                ? 'عرض بياني خطي'
                                : 'عرض بأعمدة',
                            onPressed: () => _update(() =>
                                chart = chart == 'bars' ? 'line' : 'bars'),
                            icon: Icon(chart == 'bars'
                                ? Icons.show_chart_rounded
                                : Icons.bar_chart_rounded)),
                      ]),
                  const SizedBox(height: 14),
                  HorizonFlow(spacing: 10, runSpacing: 10, children: [
                    HorizonInfoChip(
                        avatar: const Icon(Icons.verified_outlined),
                        label: Text('الفترة الحالية: $total')),
                    HorizonInfoChip(
                        avatar: const Icon(Icons.history_outlined),
                        label: Text('السابقة: $previous')),
                    HorizonInfoChip(
                        avatar: Icon(
                            total >= previous
                                ? Icons.trending_up
                                : Icons.trending_down,
                            color:
                                total >= previous ? Colors.teal : scheme.error),
                        label: Text('الفرق: $differenceText')),
                  ]),
                  const SizedBox(height: 10),
                  if (total == 0)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                            'لا توجد إنجازات محفوظة لهذه الفترة. يمكنك تغيير المدة أو اختيار نوع آخر.',
                            style: theme.textTheme.bodyMedium)),
                  if (chart == 'line')
                    _buildLine(buckets)
                  else
                    SizedBox(
                        height: 194,
                        child: LayoutBuilder(builder: (ctx, box) {
                          final barW = (box.maxWidth /
                                  (buckets.isEmpty ? 1 : buckets.length))
                              .clamp(30.0, 86.0)
                              .toDouble();
                          final requiredWidth = buckets.length * barW;
                          return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                  width: requiredWidth < box.maxWidth
                                      ? box.maxWidth
                                      : requiredWidth,
                                  child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        for (final bucket in buckets)
                                          Expanded(
                                              child: Tooltip(
                                                  message:
                                                      '${_day(bucket.start)}: ${bucket.count} إنجاز — اضغط للتفاصيل',
                                                  child: InkWell(
                                                      onTap: () =>
                                                          _details(bucket),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                      child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal: 3,
                                                                  vertical: 5),
                                                          child: Column(
                                                              mainAxisAlignment:
                                                                  MainAxisAlignment
                                                                      .end,
                                                              children: [
                                                                Text(
                                                                    '${bucket.count}',
                                                                    style: theme
                                                                        .textTheme
                                                                        .labelMedium
                                                                        ?.copyWith(
                                                                            fontWeight:
                                                                                FontWeight.bold)),
                                                                const SizedBox(
                                                                    height: 7),
                                                                TweenAnimationBuilder<
                                                                        double>(
                                                                    duration: MediaQuery.disableAnimationsOf(
                                                                            context)
                                                                        ? Duration
                                                                            .zero
                                                                        : const Duration(
                                                                            milliseconds:
                                                                                260),
                                                                    tween: Tween(
                                                                        end: bucket.count /
                                                                            highest),
                                                                    builder: (ctx,
                                                                            ratio,
                                                                            _) =>
                                                                        Container(
                                                                          height: mathHeight(
                                                                              ratio,
                                                                              chart),
                                                                          decoration: BoxDecoration(
                                                                              borderRadius: AcademyDesignMetrics.scaled(context, 9),
                                                                              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
                                                                                accent.withValues(alpha: .9),
                                                                                Color.lerp(accent, scheme.tertiary, .6)!.withValues(alpha: .68),
                                                                              ]),
                                                                              border: Border.all(color: selected == bucket ? scheme.secondary : accent.withValues(alpha: .26))),
                                                                        )),
                                                                const SizedBox(
                                                                    height: 8),
                                                                Text(
                                                                    '${bucket.start.day}/${bucket.start.month}',
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style: theme
                                                                        .textTheme
                                                                        .labelSmall),
                                                              ]))))),
                                      ])));
                        })),
                  const SizedBox(height: 10),
                  HorizonFlow(spacing: 8, runSpacing: 6, children: [
                    OutlinedButton.icon(
                        onPressed: _copy,
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('نسخ تقرير الفترة')),
                    FilledButton.tonalIcon(
                        onPressed: busy ? null : _export,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('حفظ تقرير الفترة')),
                  ]),
                ])));
  }

  Widget _buildLine(List<DashboardPeriodBucket> buckets) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
          height: 140,
          child: CustomPaint(
              painter: _PeriodLinePainter(
                  values: [for (final bucket in buckets) bucket.count],
                  color: widget.accent ?? theme.colorScheme.primary,
                  grid: theme.colorScheme.outlineVariant))),
      const SizedBox(height: 8),
      SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final bucket in buckets)
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Tooltip(
                      message: 'فتح ${_day(bucket.start)}',
                      child: ActionChip(
                          onPressed: () => _details(bucket),
                          label: Text(
                              '${bucket.start.day}/${bucket.start.month}: ${bucket.count}')))),
          ])),
    ]);
  }

  static double mathHeight(double ratio, String chart) => 13 + (ratio * 118);
}

class _PeriodLinePainter extends CustomPainter {
  const _PeriodLinePainter(
      {required this.values, required this.color, required this.grid});
  final List<int> values;
  final Color color, grid;
  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final max = values.fold<int>(1, (n, v) => v > n ? v : n);
    final pad = 18.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;
    final gridPaint = Paint()
      ..color = grid.withValues(alpha: .58)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = pad + h * i / 4;
      canvas.drawLine(Offset(pad, y), Offset(size.width - pad, y), gridPaint);
    }
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x =
          pad + (values.length == 1 ? w / 2 : w * i / (values.length - 1));
      final y = pad + h * (1 - values[i] / max);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke);
    for (var i = 0; i < values.length; i++) {
      final x =
          pad + (values.length == 1 ? w / 2 : w * i / (values.length - 1));
      final y = pad + h * (1 - values[i] / max);
      canvas.drawCircle(Offset(x, y), 3.1, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _PeriodLinePainter old) =>
      old.color != color ||
      old.grid != grid ||
      old.values.toString() != values.toString();
}
