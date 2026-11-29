import '../learning/day_plan_schedule.dart';
import '../learning/study_duration.dart';
import 'home_hub.dart';
import 'home_urgency.dart';
import 'urgent_priority_engine.dart';

/// Read-only operational insights. Does not alter dates, tasks, or notifications.
/// All windows use local calendar dates; precise deadlines retain their clock.
class UrgentOperationsInsights {
  static Map<String, dynamic> analyze(
      List<Map<String, dynamic>> tasks, DateTime now,
      {int dailyCapacityMinutes = 120, int days = 7}) {
    if (dailyCapacityMinutes < 1 || dailyCapacityMinutes > 1440) {
      throw ArgumentError.value(dailyCapacityMinutes, 'dailyCapacityMinutes');
    }
    if (days < 1 || days > 31) throw ArgumentError.value(days, 'days');
    final seen = <String>{};
    final duplicates = <String>{};
    final valid = <Map<String, dynamic>>[];
    for (final task in tasks) {
      final id = task['id']?.toString() ?? '';
      if (id.isEmpty || !seen.add(id)) {
        if (id.isNotEmpty) duplicates.add(id);
        continue;
      }
      if (HomeHub.validDate(task['date']) != null) valid.add(task);
    }
    // Duplicate identifiers are ambiguous: exclude all their records from
    // advice rather than selecting an arbitrary record.
    final safe = valid
        .where((row) => !duplicates.contains(row['id']?.toString()))
        .toList();
    final assessed =
        UrgentPriorityEngine.assess(safe, now, horizonHours: days * 24);
    final daily = <Map<String, dynamic>>[];
    var totalDemand = 0;
    var totalCapacity = 0;
    for (var offset = 0; offset < days; offset++) {
      final date = DateTime(now.year, now.month, now.day + offset);
      final key = HomeHub.day(date);
      final scheduled = safe
          .where((row) => row['done'] != true && row['date'] == key)
          .toList();
      final seconds = scheduled.fold<int>(
          0, (sum, row) => sum + StudyDuration.seconds(row));
      final capacity = dailyCapacityMinutes * 60;
      totalDemand += seconds;
      totalCapacity += capacity;
      daily.add({
        'date': key,
        'taskCount': scheduled.length,
        'demandSeconds': seconds,
        'capacitySeconds': capacity,
        'excessSeconds': seconds > capacity ? seconds - capacity : 0,
        'freeSeconds': seconds < capacity ? capacity - seconds : 0
      });
    }
    final late = safe.where((row) => HomeUrgency.isOverdue(row, now)).toList();
    final postponed =
        safe.where((row) => row['postponeReason'] != null).toList();
    final reasons = <String, int>{};
    for (final row in postponed) {
      final reason = row['postponeReason']?.toString().trim() ?? '';
      if (reason.isNotEmpty) reasons[reason] = (reasons[reason] ?? 0) + 1;
    }
    final warnings = <String>[];
    if (duplicates.isNotEmpty) {
      warnings.add('معرّفات مكررة: ${duplicates.length}؛ استُبعدت من التحليل');
    }
    if (late.isNotEmpty) {
      warnings.add('مهام متأخرة: ${late.length}؛ راجع خطة التعافي');
    }
    if (totalDemand > totalCapacity) {
      warnings.add('الطلب يتجاوز السعة خلال فترة التحليل');
    }
    if (daily.any((row) => (row['excessSeconds'] as int) > 0)) {
      warnings.add('توجد أيام تتجاوز السعة اليومية؛ يمكن إعادة توزيعها يدويًا');
    }
    return {
      'daily': daily,
      'demandSeconds': totalDemand,
      'capacitySeconds': totalCapacity,
      'overdueCount': late.length,
      'postponedCount': postponed.length,
      'postponeReasons': reasons,
      'duplicateIds': duplicates.toList()..sort(),
      'warnings': warnings,
      'topPriorities': assessed.take(10).toList(),
      'conflicts': DayPlanSchedule.conflictDetails(safe).length,
    };
  }
}
