import 'home_hub.dart';
import '../learning/study_planner.dart';

/// One in-app feed for plan deadlines and planner sessions.
/// Snoozes affect this feed only; OS notifications are managed by the planner.
class HomeAlerts {
  static const key = 'home_alert_snoozes_v1';
  static List<String> validateSnoozes(List<Map<String, dynamic>> records) {
    final ids = <String>{};
    final errors = <String>[];
    for (final r in records) {
      final id = r['id'];
      if (id is! String ||
          id.isEmpty ||
          !ids.add(id) ||
          r['title'] is! String ||
          DateTime.tryParse(r['until']?.toString() ?? '') == null) {
        errors.add('تنبيه مؤجل غير صالح');
      }
    }
    return errors;
  }

  static List<Map<String, dynamic>> upcoming({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> sessions,
    required List<Map<String, dynamic>> snoozes,
    required DateTime now,
    int days = 7,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final end = today.add(Duration(days: days));
    final suppress = {
      for (final row in snoozes)
        if ((DateTime.tryParse(row['until']?.toString() ?? '')?.isAfter(now) ??
            false))
          row['id']?.toString()
    };
    final result = <Map<String, dynamic>>[];
    for (final row in plan) {
      if (row['done'] == true) continue;
      final date = HomeHub.validDate(row['date']);
      final id = 'task:${row['id']}';
      if (date == null || date.isAfter(end) || suppress.contains(id)) continue;
      result.add({
        'id': id,
        'sourceId': row['id'],
        'type': 'task',
        'title': row['title']?.toString() ?? 'مهمة',
        'due': row['date'],
        'overdue': date.isBefore(today),
        'sortAt': date.toIso8601String()
      });
    }
    for (final row in sessions) {
      if (!StudyPlanner.validSession(row) || row['done'] == true) continue;
      final date = StudyPlanner.parseTime(row['startsAt']);
      final id = 'session:${row['id']}';
      if (date == null ||
          date.isBefore(now) ||
          date.isAfter(end) ||
          suppress.contains(id)) {
        continue;
      }
      result.add({
        'id': id,
        'sourceId': row['id'],
        'type': 'session',
        'title': row['title']?.toString() ?? 'جلسة',
        'due': HomeHub.localTimestamp(row['startsAt']),
        'overdue': false,
        'sortAt': date.toIso8601String()
      });
    }
    result.sort(
        (a, b) => a['sortAt'].toString().compareTo(b['sortAt'].toString()));
    return result;
  }

  static List<Map<String, dynamic>> snooze(
      List<Map<String, dynamic>> original, String id, DateTime until) {
    if (id.isEmpty) throw const FormatException('Invalid alert');
    final next = original
        .where((r) => r['id'] != id)
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    next.add({
      'id': id,
      'title': 'تأجيل عرض تنبيه',
      'until': until.toIso8601String()
    });
    return next;
  }
}
