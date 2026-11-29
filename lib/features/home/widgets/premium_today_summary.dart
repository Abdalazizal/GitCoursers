import 'package:flutter/material.dart';
import '../../../core/learning/study_duration.dart';
import '../../../app/widgets/horizon_mountain_art.dart';

/// Responsive, data-driven summary — never inserts invented learning figures.
class PremiumTodaySummary extends StatelessWidget {
  const PremiumTodaySummary(
      {super.key,
      required this.date,
      required this.completed,
      required this.total,
      required this.plannedMinutes,
      required this.completedMinutes,
      this.plannedSeconds,
      this.completedSeconds,
      required this.onPrevious,
      required this.onNext,
      required this.onPickDate,
      required this.onAdd,
      required this.onFocus,
      required this.onCoach,
      required this.onSelectDate});
  final DateTime date;
  final int completed, total, plannedMinutes, completedMinutes;
  final int? plannedSeconds, completedSeconds;
  final VoidCallback onPrevious, onNext, onPickDate, onAdd, onFocus, onCoach;
  final ValueChanged<DateTime> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ratio = total == 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
    final day =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return Container(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [colors.primary, colors.tertiary, colors.primary]),
            boxShadow: [
              BoxShadow(
                  color: colors.primary.withValues(alpha: .20),
                  blurRadius: 20,
                  offset: const Offset(0, 8))
            ]),
        padding: const EdgeInsets.all(18),
        child: Stack(children: [
          const Positioned.fill(
              child: IgnorePointer(
                  child: CustomPaint(
                      painter: HorizonMountainPainter(opacity: .20)))),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 10,
                spacing: 10,
                children: [
                  const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('خطة اليوم',
                            style: TextStyle(
                                fontSize: 27,
                                fontWeight: FontWeight.w900,
                                color: Colors.white)),
                        Text('رتّب أولوياتك وابدأ إنجازاتك خطوة بخطوة',
                            style: TextStyle(color: Colors.white)),
                      ]),
                  FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: colors.primary),
                      onPressed: onAdd,
                      icon: const Icon(Icons.add_circle_outline_rounded),
                      label: const Text('مهمة جديدة')),
                ]),
            const SizedBox(height: 15),
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  IconButton(
                      tooltip: 'اليوم السابق',
                      onPressed: onPrevious,
                      icon: const Icon(Icons.chevron_right_rounded,
                          color: Colors.white)),
                  Expanded(
                      child: TextButton.icon(
                          onPressed: onPickDate,
                          icon: const Icon(Icons.calendar_month_rounded,
                              color: Colors.white),
                          label: Text(day,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)))),
                  IconButton(
                      tooltip: 'اليوم التالي',
                      onPressed: onNext,
                      icon: const Icon(Icons.chevron_left_rounded,
                          color: Colors.white)),
                ])),
            const SizedBox(height: 11),
            // Every date button changes the same selectedDate used by the task
            // and academic-calendar queries; never shows invented appointments.
            LayoutBuilder(builder: (context, constraints) {
              final monday = DateTime(
                  date.year, date.month, date.day - (date.weekday - 1));
              final days = List.generate(
                  7, (index) => monday.add(Duration(days: index)));
              return Wrap(spacing: 6, runSpacing: 6, children: [
                for (final d in days)
                  Tooltip(
                    message: '${d.year}/${d.month}/${d.day}',
                    child: ChoiceChip(
                        label: Text('${_dayLabel(d.weekday)} ${d.day}'),
                        selected: DateUtils.isSameDay(d, date),
                        onSelected: (_) => onSelectDate(d),
                        selectedColor: Colors.white,
                        labelStyle: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: DateUtils.isSameDay(d, date)
                                ? colors.primary
                                : Colors.white),
                        backgroundColor: Colors.white.withValues(alpha: .14),
                        side: BorderSide(
                            color: Colors.white.withValues(alpha: .35))),
                  ),
              ]);
            }),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, box) {
              final two = box.maxWidth < 570;
              return Wrap(spacing: 9, runSpacing: 9, children: [
                _stat('المهام', '$completed / $total', Icons.task_alt_rounded,
                    two ? (box.maxWidth - 9) / 2 : (box.maxWidth - 27) / 4),
                _stat(
                    'نسبة الإنجاز',
                    '${(ratio * 100).round()}%',
                    Icons.insights_rounded,
                    two ? (box.maxWidth - 9) / 2 : (box.maxWidth - 27) / 4),
                _stat(
                    'الوقت المخطط',
                    StudyDuration.label(plannedSeconds ?? plannedMinutes * 60),
                    Icons.schedule_rounded,
                    two ? (box.maxWidth - 9) / 2 : (box.maxWidth - 27) / 4),
                _stat(
                    'الوقت المنجز',
                    StudyDuration.label(
                        completedSeconds ?? completedMinutes * 60),
                    Icons.verified_rounded,
                    two ? (box.maxWidth - 9) / 2 : (box.maxWidth - 27) / 4),
              ]);
            }),
            const SizedBox(height: 15),
            ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 10,
                    backgroundColor: Colors.white.withValues(alpha: .24),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF6FFFE3)))),
            const SizedBox(height: 13),
            Wrap(spacing: 10, runSpacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: onCoach,
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                          color: Colors.white.withValues(alpha: .6))),
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: const Text('تنظيم وقتي')),
              OutlinedButton.icon(
                  onPressed: onFocus,
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                          color: Colors.white.withValues(alpha: .6))),
                  icon: const Icon(Icons.timer_rounded),
                  label: const Text('جلسة تركيز')),
            ]),
          ])
        ]));
  }

  String _dayLabel(int day) => switch (day) {
        1 => 'الإثنين',
        2 => 'الثلاثاء',
        3 => 'الأربعاء',
        4 => 'الخميس',
        5 => 'الجمعة',
        6 => 'السبت',
        _ => 'الأحد',
      };

  Widget _stat(String title, String number, IconData icon, double width) =>
      Container(
          width: width,
          constraints: const BoxConstraints(minHeight: 90),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .16),
              border: Border.all(color: Colors.white.withValues(alpha: .21)),
              borderRadius: BorderRadius.circular(17)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(height: 3),
            Text(number,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Colors.white)),
            Text(title,
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ]));
}
