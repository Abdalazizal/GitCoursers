import 'package:flutter/material.dart';

/// Date shortcuts that change only the visible calendar range. They do not
/// create, cancel, or reschedule any appointment in the user's local store.
class CalendarDateShortcuts extends StatelessWidget {
  const CalendarDateShortcuts(
      {super.key, required this.selected, required this.onChoose});

  final DateTime selected;
  final ValueChanged<DateTime> onChoose;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final startOfSelectedDay =
        DateTime(selected.year, selected.month, selected.day);
    // Week navigation must advance from the date the student is viewing.
    // Using 'today' always jumps back to the current week unexpectedly.
    final nextWeek = DateTime(selected.year, selected.month, selected.day + 7);
    final previousWeek =
        DateTime(selected.year, selected.month, selected.day - 7);
    return Wrap(spacing: 7, runSpacing: 5, children: [
      ChoiceChip(
          avatar: const Icon(Icons.today_outlined, size: 17),
          label: const Text('اليوم'),
          selected: startOfSelectedDay == today,
          onSelected: (_) => onChoose(today)),
      ChoiceChip(
          avatar: const Icon(Icons.wb_sunny_outlined, size: 17),
          label: const Text('غدًا'),
          selected: startOfSelectedDay == tomorrow,
          onSelected: (_) => onChoose(tomorrow)),
      ActionChip(
          avatar: const Icon(Icons.history_rounded, size: 17),
          label: const Text('قبل أسبوع من المعروض'),
          onPressed: () => onChoose(previousWeek)),
      ChoiceChip(
          avatar: const Icon(Icons.date_range_outlined, size: 17),
          label: const Text('بعد أسبوع من المعروض'),
          selected: false,
          onSelected: (_) => onChoose(nextWeek)),
    ]);
  }
}
