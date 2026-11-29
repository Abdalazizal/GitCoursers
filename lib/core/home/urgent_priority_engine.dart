import '../learning/day_plan_schedule.dart';
import '../learning/study_duration.dart';
import 'home_hub.dart';
import 'home_urgency.dart';

/// Deterministic, explainable urgency assessment. Never mutates task records.
/// Scores are advisory; they do not reschedule or complete tasks.
class UrgentPriorityEngine {
  static List<Map<String, dynamic>> assess(
      List<Map<String, dynamic>> tasks, DateTime now,
      {int horizonHours = 72}) {
    if (horizonHours < 1 || horizonHours > 720) {
      throw ArgumentError.value(horizonHours, 'horizonHours');
    }
    final conflictCounts = <String, int>{};
    for (final conflict in DayPlanSchedule.conflictDetails(tasks)) {
      for (final key in ['firstId', 'secondId']) {
        final id = conflict[key]?.toString() ?? '';
        if (id.isNotEmpty) conflictCounts[id] = (conflictCounts[id] ?? 0) + 1;
      }
    }
    final result = <Map<String, dynamic>>[];
    for (final task in tasks) {
      if (task['done'] == true) continue;
      final day = HomeHub.validDate(task['date']);
      if (day == null) continue;
      final at = DayPlanSchedule.start(task);
      // Date-only tasks have no fabricated clock deadline. Their remaining
      // calendar days are used for broad priority, not minute-precise lateness.
      final days = DateTime(day.year, day.month, day.day)
          .difference(DateTime(now.year, now.month, now.day))
          .inDays;
      final minutesToDeadline = at?.difference(now).inMinutes;
      final overdue = HomeUrgency.isOverdue(task, now);
      if (!overdue &&
          (at != null
              ? at.isAfter(now.add(Duration(hours: horizonHours)))
              : days > (horizonHours + 23) ~/ 24)) {
        continue;
      }
      final reasons = <String>[];
      var score = 0;
      if (overdue) {
        score += 65;
        reasons.add('تجاوز الموعد');
        if (at != null) {
          final lateHours = now.difference(at).inHours;
          score += lateHours.clamp(0, 48);
        } else {
          score += (-days * 8).clamp(0, 48);
        }
      } else if (at != null) {
        final minutes = minutesToDeadline!;
        if (minutes <= 60) {
          score += 55;
          reasons.add('خلال ساعة');
        } else if (minutes <= 360) {
          score += 40;
          reasons.add('خلال 6 ساعات');
        } else if (minutes <= 1440) {
          score += 25;
          reasons.add('خلال يوم');
        } else {
          score += 10;
        }
      } else if (days == 0) {
        score += 25;
        reasons.add('مستحقة اليوم دون ساعة محددة');
      } else if (days == 1) {
        score += 15;
      }
      if (task['escalatedBy'] != null) {
        score += 35;
        reasons.add('مرتبطة باختبار قريب');
      }
      final conflicts = conflictCounts[task['id']?.toString()] ?? 0;
      if (conflicts > 0) {
        score += (conflicts * 10).clamp(0, 30);
        reasons.add('تعارض مع $conflicts موعد');
      }
      final seconds = StudyDuration.seconds(task);
      if (seconds > 3600) {
        score += 10;
        reasons.add('تحتاج وقتًا طويلًا');
      }
      final risk = score >= 90
          ? 'critical'
          : score >= 55
              ? 'high'
              : score >= 25
                  ? 'medium'
                  : 'low';
      result.add({
        ...task,
        'priorityScore': score,
        'priorityRisk': risk,
        'priorityReasons': reasons,
        'conflictCount': conflicts,
        'minutesToDeadline': minutesToDeadline
      });
    }
    result.sort((a, b) {
      final score =
          (b['priorityScore'] as int).compareTo(a['priorityScore'] as int);
      if (score != 0) return score;
      final aDay = DayPlanSchedule.start(a) ?? HomeHub.validDate(a['date'])!;
      final bDay = DayPlanSchedule.start(b) ?? HomeHub.validDate(b['date'])!;
      final date = aDay.compareTo(bDay);
      return date != 0
          ? date
          : (a['id']?.toString() ?? '').compareTo(b['id']?.toString() ?? '');
    });
    return result;
  }

  static Map<String, int> summary(List<Map<String, dynamic>> assessed) => {
        for (final risk in ['critical', 'high', 'medium', 'low'])
          risk: assessed.where((row) => row['priorityRisk'] == risk).length,
        'conflicted':
            assessed.where((row) => (row['conflictCount'] as int) > 0).length,
      };
}
