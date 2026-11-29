import '../learning/study_plan.dart';

/// Read-only, deterministic decision brief from the learner's persisted tasks.
/// No fabricated metrics, network calls or mutations of source records.
class StudentDashboardBrief {
  const StudentDashboardBrief._();

  static Map<String, int> calculate(List<Map<String, dynamic>> tasks,
      {required DateTime now}) {
    final today = DateTime(now.year, now.month, now.day);
    var overdue = 0;
    var dueToday = 0;
    var nextSevenDays = 0;
    var completed = 0;
    var urgent = 0;
    var invalidDates = 0;
    var remainingSeconds = 0;
    for (final task in tasks) {
      if (task['done'] == true) {
        completed++;
        continue;
      }
      final date = StudyPlan.parseDateOnly(task['date']);
      if (date == null) {
        invalidDates++;
        continue;
      }
      if (date.isBefore(today)) {
        overdue++;
      } else if (date == today) {
        dueToday++;
      } else if (date.isBefore(today.add(const Duration(days: 8)))) {
        nextSevenDays++;
      }
      if (task['priority'] == 'urgent' || task['priority'] == 'high') urgent++;
      final seconds = task['durationSeconds'];
      final minutes = task['minutes'];
      if (seconds is int && seconds > 0 && seconds <= 28800) {
        remainingSeconds += seconds;
      } else if (minutes is int && minutes > 0 && minutes <= 480) {
        remainingSeconds += minutes * 60;
      }
    }
    return {
      'overdue': overdue,
      'dueToday': dueToday,
      'nextSevenDays': nextSevenDays,
      'completed': completed,
      'urgent': urgent,
      'invalidDates': invalidDates,
      'remainingSeconds': remainingSeconds,
    };
  }

  static String recommendation(Map<String, int> brief) {
    if ((brief['invalidDates'] ?? 0) > 0) {
      return 'بعض المهام تفتقد تاريخًا صالحًا؛ راجع بيانات الخطة قبل الاعتماد على المواعيد.';
    }
    if ((brief['overdue'] ?? 0) > 0) {
      return 'ابدأ بمراجعة المهام المتأخرة، وأنجزها أو أعد جدولتها.';
    }
    if ((brief['dueToday'] ?? 0) > 0) {
      return 'لديك مهام مستحقة اليوم؛ اختر المهمة الأعلى أولوية وابدأ بها.';
    }
    if ((brief['nextSevenDays'] ?? 0) > 0) {
      return 'لا توجد استحقاقات اليوم؛ حضّر للمهام القادمة خلال الأسبوع.';
    }
    return 'لا توجد مهام غير مكتملة بموعد قريب؛ يمكنك إعداد خطة جديدة.';
  }
}
