import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/academy_select_field.dart';
import 'package:flutter/material.dart';
import '../../../core/calendar/calendar_view_preferences.dart';

/// Visual-only calendar controls; the parent owns persistence and error handling.
class CalendarViewControls extends StatelessWidget {
  const CalendarViewControls(
      {super.key,
      required this.value,
      required this.onChanged,
      required this.busy,
      required this.onRestore});
  final CalendarViewPreferences value;
  final ValueChanged<CalendarViewPreferences> onChanged;
  final VoidCallback onRestore;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: AcademyDesignMetrics.scaled(context, 20),
        border:
            Border.all(color: theme.colorScheme.primary.withValues(alpha: .25)),
        gradient: LinearGradient(colors: [
          theme.colorScheme.primary.withValues(alpha: .12),
          theme.colorScheme.surface,
        ]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.tune_rounded, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
              child: Text('تخصيص عرض التقويم',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800))),
          TextButton.icon(
              onPressed: busy ? null : onRestore,
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('استعادة الافتراضي')),
        ]),
        const SizedBox(height: 8),
        Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              const Icon(Icons.open_in_new_rounded, size: 18),
              const Text('الصفحة الافتراضية عند فتح التقويم'),
              ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: 290, minWidth: 185),
                  child: AcademySelectField<int>(
                    label: 'الصفحة الافتراضية',
                    icon: Icons.calendar_view_month_rounded,
                    value: value.initialTab,
                    enabled: !busy,
                    options: const {
                      0: 'اليوم',
                      1: 'الأسبوع',
                      2: 'الشهر',
                      3: 'الخطط',
                      4: 'المواعيد',
                      5: 'تسليم المشاريع',
                      6: 'الاختبارات',
                      7: 'التكرار',
                      8: 'إعادة الجدولة',
                      9: 'المنطقة الزمنية',
                    },
                    onChanged: (tab) {
                      if (tab != null) {
                        onChanged(value.copyWith(initialTab: tab));
                      }
                    },
                  )),
            ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(
              avatar: const Icon(Icons.view_agenda_outlined, size: 17),
              label: const Text('صفوف مريحة'),
              selected: !value.compactRows,
              onSelected: busy
                  ? null
                  : (_) => onChanged(value.copyWith(compactRows: false))),
          ChoiceChip(
              avatar: const Icon(Icons.density_small_rounded, size: 17),
              label: const Text('صفوف مكثفة'),
              selected: value.compactRows,
              onSelected: busy
                  ? null
                  : (_) => onChanged(value.copyWith(compactRows: true))),
          ChoiceChip(
              avatar: const Icon(Icons.arrow_upward_rounded, size: 17),
              label: const Text('الأقدم أولاً'),
              selected: !value.newestFirst,
              onSelected: busy
                  ? null
                  : (_) => onChanged(value.copyWith(newestFirst: false))),
          ChoiceChip(
              avatar: const Icon(Icons.arrow_downward_rounded, size: 17),
              label: const Text('الأحدث أولاً'),
              selected: value.newestFirst,
              onSelected: busy
                  ? null
                  : (_) => onChanged(value.copyWith(newestFirst: true))),
          FilterChip(
              label: const Text('إظهار المنجزة'),
              selected: value.showCompleted,
              onSelected: busy
                  ? null
                  : (v) => onChanged(value.copyWith(showCompleted: v))),
          FilterChip(
              label: const Text('التقويم المصغر'),
              selected: value.showMiniMap,
              onSelected: busy
                  ? null
                  : (v) => onChanged(value.copyWith(showMiniMap: v))),
          FilterChip(
              avatar: const Icon(Icons.notifications_active_outlined, size: 17),
              label: const Text('لوحة التذكيرات'),
              selected: value.showReminderPanel,
              onSelected: busy
                  ? null
                  : (v) => onChanged(value.copyWith(showReminderPanel: v))),
        ]),
        const SizedBox(height: 6),
        Text(
            'تُحفظ إعدادات العرض على جهازك، دون تغيير أي موعد أو بيانات دراسية.',
            style: theme.textTheme.bodySmall),
      ]),
    );
  }
}
