import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/appearance.dart';
import '../../../app/horizon_theme_extension.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../app/widgets/horizon_mountain_art.dart';

/// Premium calendar header. Every number is supplied from saved calendar rows.
class CalendarProHero extends StatelessWidget {
  const CalendarProHero(
      {super.key,
      required this.scheduled,
      required this.completed,
      required this.onToday});
  final int scheduled, completed;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final main = theme.colorScheme.primary;
    final ext = HorizonThemeExtension.of(context);
    // White text sits on this gradient in both modes, so every stop keeps at
    // least 6:1 against white (4.5:1 is the minimum; the rest leaves room for
    // the translucent count pills and the mountain art).
    Color stop(Color c) => Appearance.ensureContrast(c, Colors.white, min: 6);
    return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
            borderRadius: AcademyDesignMetrics.scaled(context, 24),
            gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  stop(
                      Color.lerp(const Color(0xFF07172B), ext.heroStart, .79)!),
                  stop(Color.lerp(const Color(0xFF07172B), main, .65)!),
                  stop(Color.lerp(const Color(0xFF07172B), ext.heroEnd, .78)!),
                ]),
            border: Border.all(
                color: theme.colorScheme.secondary.withValues(alpha: .65)),
            boxShadow: [
              BoxShadow(color: main.withValues(alpha: .2), blurRadius: 22)
            ]),
        child: Stack(children: [
          const Positioned.fill(
              child: IgnorePointer(
                  child: CustomPaint(
                      painter: HorizonMountainPainter(opacity: .55)))),
          LayoutBuilder(builder: (context, box) {
            final title =
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.calendar_month_rounded,
                    color: Colors.white, size: 30),
                SizedBox(width: 10),
                Flexible(
                    child: Text('التقويم والتخطيط الأكاديمي',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.w900))),
              ]),
              const SizedBox(height: 7),
              const Text('خطط لمواعيدك، نظّم مهامك وتابع إنجازاتك بوضوح.',
                  style: TextStyle(color: Colors.white)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _countPill('مجدولة: $scheduled', Icons.event_available),
                _countPill('منجزة: $completed', Icons.check_circle_outline),
              ]),
            ]);
            // «موعد جديد» is the screen's floating button only: one primary
            // action per screen.
            final actions = HorizonFlow(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: onToday,
                  icon: const Icon(Icons.today_outlined),
                  label: const Text('اليوم'),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70))),
            ]);
            return box.maxWidth < 590
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, const SizedBox(height: 13), actions])
                : Row(children: [
                    Expanded(child: title),
                    const SizedBox(width: 12),
                    Flexible(child: actions)
                  ]);
          }),
        ]));
  }

  Widget _countPill(String text, IconData icon) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
          // A dark veil keeps the white count readable over the lighter
          // parts of the mountain art.
          color: Colors.black.withValues(alpha: .30),
          borderRadius: BorderRadius.circular(22)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: Colors.white, size: 17),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: Colors.white))
      ]));
}

/// Calendar month selector built from the actual stored event instances.
class CalendarProMonth extends StatelessWidget {
  const CalendarProMonth(
      {super.key,
      required this.month,
      required this.selected,
      required this.events,
      required this.onSelect,
      this.onMonthChanged});
  final DateTime month, selected;
  final List<Map<String, dynamic>> events;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<DateTime>? onMonthChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = <int, int>{};
    for (final e in events) {
      final raw = (e['instanceStartUtc'] ?? e['startUtc'])?.toString();
      final day = raw == null ? null : DateTime.tryParse(raw)?.toLocal();
      if (day != null && day.month == month.month && day.year == month.year) {
        counts[day.day] = (counts[day.day] ?? 0) + 1;
      }
    }
    final n = DateUtils.getDaysInMonth(month.year, month.month);
    final offset = DateTime(month.year, month.month).weekday - 1;
    return HorizonPanel(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Icon(Icons.calendar_view_month_rounded,
            color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
            child: Text('تقويم ${month.year}/${month.month}',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold))),
        IconButton(
            tooltip: 'الشهر السابق',
            onPressed: onMonthChanged == null
                ? null
                : () => onMonthChanged!(DateTime(month.year, month.month - 1)),
            icon: const Icon(Icons.chevron_right_rounded)),
        IconButton(
            tooltip: 'الشهر التالي',
            onPressed: onMonthChanged == null
                ? null
                : () => onMonthChanged!(DateTime(month.year, month.month + 1)),
            icon: const Icon(Icons.chevron_left_rounded)),
        TextButton(
            onPressed: () => onSelect(DateTime.now()),
            child: const Text('اليوم'))
      ]),
      const SizedBox(height: 12),
      Row(children: [
        for (final day in ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'])
          Expanded(
              child: Center(
                  child: Text(day,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.bold))))
      ]),
      for (var row = 0; row < (offset + n + 6) ~/ 7; row++)
        Row(children: [
          for (var col = 0; col < 7; col++)
            Expanded(child: Builder(builder: (context) {
              final d = row * 7 + col - offset + 1;
              if (d < 1 || d > n) return const SizedBox(height: 42);
              final date = DateTime(month.year, month.month, d);
              final current = DateUtils.isSameDay(date, selected);
              final today = DateUtils.isSameDay(date, DateTime.now());
              return Tooltip(
                  message: 'يوم $d · ${counts[d] ?? 0} موعد',
                  child: InkWell(
                      onTap: () => onSelect(date),
                      borderRadius: AcademyDesignMetrics.scaled(context, 10),
                      child: Container(
                          height: 42,
                          margin: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                              borderRadius:
                                  AcademyDesignMetrics.scaled(context, 10),
                              color: current
                                  ? theme.colorScheme.primary
                                  : today
                                      ? theme.colorScheme.primary
                                          .withValues(alpha: .12)
                                      : null,
                              border: today && !current
                                  ? Border.all(color: theme.colorScheme.primary)
                                  : null),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('$d',
                                    style: TextStyle(
                                        color: current
                                            ? Colors.white
                                            : theme.colorScheme.onSurface)),
                                if ((counts[d] ?? 0) > 0)
                                  CircleAvatar(
                                      radius: 2.5,
                                      backgroundColor: current
                                          ? Colors.white
                                          : theme.colorScheme.tertiary),
                              ]))));
            }))
        ]),
      const SizedBox(height: 6),
      Text('النقاط تدل على المواعيد المسجلة. اضغط على يوم لعرضه.',
          style: theme.textTheme.bodySmall),
    ]));
  }
}

/// Day schedule sourced from Calendar.occurrences; no placeholder events.
/// A bounded, interactive agenda. The previous layout always cut off the
/// schedule after 12 events with no way to see the remaining appointments.
/// Render only the requested batch; never create hundreds of nested tiles.
class CalendarProAgenda extends StatefulWidget {
  const CalendarProAgenda(
      {super.key,
      required this.events,
      required this.onNew,
      required this.onOpen});
  final List<Map<String, dynamic>> events;
  final VoidCallback onNew;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  State<CalendarProAgenda> createState() => _CalendarProAgendaState();
}

class _CalendarProAgendaState extends State<CalendarProAgenda> {
  static const _pageSize = 8;
  int _visible = _pageSize;

  @override
  void didUpdateWidget(covariant CalendarProAgenda oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep a manually expanded list when calendar records refresh, but reset
    // if the user moves to an entirely different day (key changes upstream).
    if (widget.events.length < _visible) {
      _visible =
          widget.events.length < _pageSize ? _pageSize : widget.events.length;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visibleCount =
        _visible < widget.events.length ? _visible : widget.events.length;
    final remaining = widget.events.length - visibleCount;
    return HorizonPanel(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.view_timeline_outlined, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
            child: Text('جدول اليوم (${widget.events.length})',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800))),
        IconButton(
            tooltip: 'موعد جديد',
            onPressed: widget.onNew,
            icon: const Icon(Icons.add_circle_outline))
      ]),
      const SizedBox(height: 6),
      if (widget.events.isEmpty)
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Center(
                child: Column(children: [
              Icon(Icons.event_available_outlined, size: 36),
              SizedBox(height: 9),
              Text('لا توجد مواعيد لهذا اليوم')
            ]))),
      for (var index = 0; index < visibleCount; index++)
        Padding(
            key: ValueKey('agenda-tile-${widget.events[index]['id']}-$index'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _CalendarEventTile(
                event: widget.events[index],
                onTap: () => widget.onOpen(widget.events[index]))),
      if (remaining > 0)
        OutlinedButton.icon(
          onPressed: () => setState(() => _visible += _pageSize),
          icon: const Icon(Icons.expand_more_rounded),
          label: Text('إظهار المزيد ($remaining متبقٍ)'),
        ),
      if (_visible > _pageSize && widget.events.length > _pageSize)
        TextButton.icon(
          onPressed: () => setState(() => _visible = _pageSize),
          icon: const Icon(Icons.expand_less_rounded),
          label: const Text('إظهار أقل'),
        ),
      OutlinedButton.icon(
          onPressed: widget.onNew,
          icon: const Icon(Icons.add),
          label: const Text('إضافة موعد أو جلسة دراسية')),
    ]));
  }
}

/// Decorative hierarchy driven by persisted event types (no invented rows).
class _CalendarEventTile extends StatelessWidget {
  const _CalendarEventTile({required this.event, required this.onTap});
  final Map<String, dynamic> event;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final type = event['type']?.toString() ?? 'study';
    // Explicit per-event palette wins. Legacy events keep their semantic
    // subject colors, so previously saved appointments look the same.
    final userColor = event['labelColor']?.toString();
    final accent = switch (userColor) {
      'blue' => const Color(0xFF246DEB),
      'cyan' => const Color(0xFF0BADC8),
      'green' => const Color(0xFF09A789),
      'purple' => const Color(0xFF8C52E9),
      'orange' => const Color(0xFFE59832),
      _ => switch (type) {
          'exam' => const Color(0xFF8053DD),
          'project' => const Color(0xFFEB9A31),
          'meeting' => const Color(0xFF159EC1),
          'study' => const Color(0xFF08AFA7),
          _ => theme.colorScheme.primary,
        },
    };
    final symbol = switch (type) {
      'exam' => Icons.quiz_outlined,
      'project' => Icons.layers_outlined,
      'meeting' => Icons.groups_outlined,
      'study' => Icons.menu_book_outlined,
      _ => Icons.event_outlined,
    };
    final raw = (event['instanceStartUtc'] ?? event['startUtc'])?.toString();
    final local = raw == null ? null : DateTime.tryParse(raw)?.toLocal();
    final time =
        local == null ? '—' : TimeOfDay.fromDateTime(local).format(context);
    return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AcademyDesignMetrics.scaled(context, 15),
          child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
              decoration: BoxDecoration(
                  borderRadius: AcademyDesignMetrics.scaled(context, 15),
                  color: accent.withValues(alpha: .08),
                  border: BorderDirectional(
                      end: BorderSide(color: accent, width: 3.5))),
              child: Row(children: [
                Container(
                    width: 65,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: AcademyDesignMetrics.scaled(context, 10)),
                    child: Text(time,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall
                            ?.copyWith(fontWeight: FontWeight.w800))),
                const SizedBox(width: 9),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      Text(event['title']?.toString() ?? 'موعد',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      if (event['priority'] == 'urgent' ||
                          event['priority'] == 'high')
                        Text(
                            event['priority'] == 'urgent'
                                ? 'عاجلة'
                                : 'أولوية عالية',
                            style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.error,
                                fontWeight: FontWeight.w800)),
                    ])),
                Icon(symbol, color: accent),
                const SizedBox(width: 5),
                Icon(Icons.chevron_left_rounded,
                    color: theme.colorScheme.onSurfaceVariant),
              ])),
        ));
  }
}
