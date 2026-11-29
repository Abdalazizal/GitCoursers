import 'package:flutter/material.dart';
import 'horizon_motion_list.dart' show horizonShowTimePicker;

/// Shared user-selected local date and time; never silently fixes an hour.
/// Returns null on cancellation, preserving the previously saved value.
class HorizonDateTimeControl {
  static Future<DateTime?> pick(
    BuildContext context, {
    required DateTime initial,
    DateTime? firstDate,
    DateTime? lastDate,
    bool dateOnly = false,
  }) async {
    final first = firstDate ?? DateTime(1900);
    final last = lastDate ?? DateTime(2100);
    final safe = initial.isBefore(first)
        ? first
        : (initial.isAfter(last) ? last : initial);
    final date = await showDatePicker(
        context: context, initialDate: safe, firstDate: first, lastDate: last);
    if (date == null || !context.mounted) return null;
    if (dateOnly) return DateTime(date.year, date.month, date.day);
    final time = await horizonShowTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null || !context.mounted) return null;
    final chosen =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (chosen.isBefore(first) || chosen.isAfter(last)) return null;
    return chosen;
  }

  static String format(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')} '
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}
