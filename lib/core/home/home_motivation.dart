import 'home_hub.dart';

/// Optional positive milestones computed locally from recorded activity.
/// No streak pressure: a missed day does not remove earned milestones.
class HomeMotivation {
  static List<Map<String, dynamic>> milestones({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> focus,
    required DateTime now,
  }) {
    final completedTasks = tasks.where((r) => r['done'] == true).length;
    final completedLessons = progress.where((r) => r['status'] == 2).length;
    final verifiedFocus = focus.where((r) {
      final ended =
          DateTime.tryParse(r['endedAt']?.toString() ?? '')?.toLocal();
      return r['seconds'] is int &&
          (r['seconds'] as int) > 0 &&
          ended != null &&
          !ended.isAfter(now);
    }).toList();
    final sessions = verifiedFocus.length;
    final studiedMinutes = verifiedFocus.fold<int>(
            0, (sum, row) => sum + (row['seconds'] as int)) ~/
        60;
    final validDays = <String>{};
    for (final r in focus) {
      final stamp =
          DateTime.tryParse(r['endedAt']?.toString() ?? '')?.toLocal();
      if (stamp != null && !stamp.isAfter(now)) {
        validDays.add(HomeHub.day(stamp));
      }
    }
    final activeDays = validDays.length;
    final inputs = <(String, String, int, int)>[
      ('tasks_5', 'أنجزت 5 مهام', completedTasks, 5),
      ('tasks_25', 'أنجزت 25 مهمة', completedTasks, 25),
      ('lessons_5', 'أكملت 5 عناصر تعليمية', completedLessons, 5),
      ('focus_60', 'سجلت 60 دقيقة تركيز', studiedMinutes, 60),
      ('focus_300', 'سجلت 300 دقيقة تركيز', studiedMinutes, 300),
      ('sessions_10', 'أنهيت 10 جلسات تركيز', sessions, 10),
      ('days_5', 'درست في 5 أيام مختلفة', activeDays, 5),
    ];
    return [
      for (final row in inputs)
        <String, dynamic>{
          'id': row.$1,
          'title': row.$2,
          'current': row.$3,
          'target': row.$4,
          'earned': row.$3 >= row.$4,
          'ratio': (row.$3 / row.$4).clamp(0.0, 1.0).toDouble(),
        }
    ];
  }
}
