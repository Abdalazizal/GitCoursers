import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../core/calendar/calendar_reminder_rules.dart';

/// Actual upcoming reminders, never fabricated counters or sample dates.
class CalendarReminderStrip extends StatelessWidget {
  const CalendarReminderStrip(
      {super.key,
      required this.reminders,
      required this.onShowAll,
      required this.onToggleAndroid,
      required this.androidEnabled,
      required this.busy,
      required this.androidSupported,
      this.horizonDays = 7,
      this.onHorizonChanged,
      this.onOpenReminder});

  final List<CalendarReminder> reminders;
  final VoidCallback onShowAll;
  final VoidCallback? onToggleAndroid;
  final bool androidEnabled, busy, androidSupported;
  final int horizonDays;
  final ValueChanged<int>? onHorizonChanged;
  final ValueChanged<CalendarReminder>? onOpenReminder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return HorizonPanel(
        child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Wraps on narrow phones / large text instead of overflowing.
        Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.notifications_active_outlined, color: color),
                const SizedBox(width: 8),
                Flexible(
                    child: Text('تذكيرات التقويم',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800))),
              ]),
              TextButton.icon(
                  onPressed: onShowAll,
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('مركز التنبيهات')),
            ]),
        const SizedBox(height: 5),
        Text(
            'التذكيرات خلال $horizonDays يومًا · ${reminders.length} تنبيه مجدول للعرض (بحد أقصى 40)',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 7, runSpacing: 7, children: [
          for (final days in const [7, 14, 30])
            ChoiceChip(
                label: Text('$days أيام'),
                selected: horizonDays == days,
                onSelected: busy || onHorizonChanged == null
                    ? null
                    : (_) => onHorizonChanged!(days)),
        ]),
        const SizedBox(height: 9),
        if (reminders.isEmpty)
          const HorizonInlineEmpty(
              'لا توجد تذكيرات قادمة. أضف موعدًا واختر موعد التنبيه من محرر المواعيد.'),
        for (final alarm in reminders.take(3))
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: InkWell(
                  onTap: onOpenReminder == null
                      ? null
                      : () => onOpenReminder!(alarm),
                  borderRadius: AcademyDesignMetrics.scaled(context, 12),
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 5, horizontal: 3),
                      child: Row(children: [
                        CircleAvatar(
                            radius: 15,
                            backgroundColor: color.withValues(alpha: .12),
                            child: Icon(Icons.alarm_rounded,
                                color: color, size: 18)),
                        const SizedBox(width: 9),
                        Expanded(
                            child: Text(alarm.title,
                                maxLines: 2, overflow: TextOverflow.ellipsis)),
                        Text(
                            '${alarm.notifyAtUtc.toLocal().day}/${alarm.notifyAtUtc.toLocal().month} '
                            '${alarm.notifyAtUtc.toLocal().hour.toString().padLeft(2, '0')}:'
                            '${alarm.notifyAtUtc.toLocal().minute.toString().padLeft(2, '0')}',
                            style: theme.textTheme.labelSmall),
                        if (onOpenReminder != null) ...[
                          const SizedBox(width: 5),
                          Icon(Icons.open_in_new_rounded,
                              size: 16, color: color),
                        ],
                      ])))),
        if (reminders.length > 3)
          Text('و${reminders.length - 3} تذكيرات إضافية',
              style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (androidSupported)
          SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('تنبيهات الهاتف (Android)'),
              subtitle: const Text(
                  'تحتاج إذن إشعارات؛ تعمل حتى عند إغلاق هذه الصفحة.'),
              value: androidEnabled,
              onChanged: busy || onToggleAndroid == null
                  ? null
                  : (_) => onToggleAndroid!()),
        if (!androidSupported)
          Text(
              'على الويب: معاينة التذكيرات داخل التطبيق فقط؛ لا يوجد إشعار نظام أو إرسال خارجي.',
              style: theme.textTheme.bodySmall),
      ],
    ));
  }
}
