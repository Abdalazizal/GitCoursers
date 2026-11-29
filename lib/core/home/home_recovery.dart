import 'home_hub.dart';
import '../learning/study_duration.dart';

/// A user-reviewed suggestion to spread overdue items across days. It never
/// changes future tasks, completed tasks, lesson progress or event history.
class HomeRecovery {
  static Map<String, dynamic> proposal({
    required List<Map<String, dynamic>> tasks,
    required DateTime now,
    required int dailyMinutes,
    int horizonDays = 14,
  }) {
    if (dailyMinutes < 15 ||
        dailyMinutes > 480 ||
        horizonDays < 1 ||
        horizonDays > 90) {
      throw const FormatException('Invalid recovery capacity');
    }
    final today = DateTime(now.year, now.month, now.day);
    final overdue = HomeHub.urgent(tasks, now);
    final updated = tasks.map((e) => Map<String, dynamic>.from(e)).toList();
    final capacitySeconds = dailyMinutes * 60;
    final slots = List<int>.filled(horizonDays, capacitySeconds);
    // Existing upcoming work reserves the day's remaining study capacity.
    for (final row in tasks) {
      if (row['done'] == true) continue;
      final date = HomeHub.validDate(row['date']);
      if (date == null || date.isBefore(today)) continue;
      final offset = date.difference(today).inDays;
      if (offset >= horizonDays) continue;
      final duration = StudyDuration.seconds(row);
      slots[offset] =
          (slots[offset] - duration).clamp(0, capacitySeconds).toInt();
    }
    var assigned = 0;
    var unassigned = 0;
    final movements = <Map<String, dynamic>>[];
    for (final item in overdue) {
      final seconds = StudyDuration.seconds(item);
      if (seconds < 1 || seconds > capacitySeconds) {
        unassigned++;
        continue;
      }
      final day = slots.indexWhere((available) => available >= seconds);
      if (day < 0) {
        unassigned++;
        continue;
      }
      slots[day] -= seconds;
      final date = HomeHub.day(today.add(Duration(days: day)));
      final index = updated.indexWhere((e) => e['id'] == item['id']);
      if (index < 0) continue;
      updated[index]['date'] = date;
      movements.add({
        'id': item['id'],
        'title': item['title'],
        'from': item['date'],
        'to': date,
        'durationSeconds': seconds,
        'minutes': StudyDuration.roundedMinutes(seconds)
      });
      assigned++;
    }
    return {
      'plan': updated,
      'movements': movements,
      'assigned': assigned,
      'unassigned': unassigned,
      'remainingSlots': slots.map(StudyDuration.roundedMinutes).toList(),
      'remainingSlotsSeconds': slots
    };
  }
}
