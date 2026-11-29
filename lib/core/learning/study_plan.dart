import 'path_insights.dart';
import 'study_duration.dart';
import 'day_plan_schedule.dart';

/// Deterministic study planning from unfinished lessons, activities and assessments.
/// Plans are drafts until the student explicitly saves them.
class StudyPlan {
  static const key = 'stage3_study_plan';

  static List<Map<String, dynamic>> generate(
    List<Map<String, dynamic>> nodes,
    List<Map<String, dynamic>> progress, {
    String? rootId,
    required DateTime start,
    int days = 7,
    int dailyMinutes = 60,
    int minutesPerItem = 30,
    int? dailySeconds,
    int? secondsPerItem,
  }) {
    final budget = dailySeconds ?? dailyMinutes * 60;
    final perItem = secondsPerItem ?? minutesPerItem * 60;
    if (days < 1 ||
        days > 90 ||
        budget < 1 ||
        budget > 28800 ||
        perItem < 1 ||
        perItem > budget) {
      throw const FormatException('Invalid study plan settings');
    }
    final capacity = budget ~/ perItem;
    final items = PathInsights.priorities(nodes, progress,
        rootId: rootId, limit: days * capacity);
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < items.length; i++) {
      final day = i ~/ capacity;
      final date = DateTime(start.year, start.month, start.day + day);
      final item = items[i];
      result.add(<String, dynamic>{
        'id': '${date.year}-${date.month}-${date.day}:${item['id']}',
        'nodeId': item['id'].toString(),
        'title': item['title'].toString(),
        'level': item['level'],
        'date': date.toIso8601String().substring(0, 10),
        'minutes': StudyDuration.roundedMinutes(perItem),
        'durationSeconds': perItem,
        'done': false,
      });
    }
    return result;
  }

  /// Accepts only a real calendar day in the canonical YYYY-MM-DD form.
  /// DateTime.parse alone may normalize overflow dates on some runtimes.
  static DateTime? parseDateOnly(Object? raw) {
    if (raw is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
      return null;
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    final canonical = '${parsed.year.toString().padLeft(4, '0')}-'
        '${parsed.month.toString().padLeft(2, '0')}-'
        '${parsed.day.toString().padLeft(2, '0')}';
    return canonical == raw ? parsed : null;
  }

  static List<String> validate(List<Map<String, dynamic>> records) {
    final errors = <String>[];
    final ids = <String>{};
    for (final row in records) {
      final id = row['id'];
      final date = row['date'];
      final minutes = row['minutes'];
      if (id is! String || id.isEmpty || !ids.add(id)) {
        errors.add('معرّف خطة مكرر أو مفقود');
      }
      if (row['nodeId'] is! String || (row['nodeId'] as String).isEmpty) {
        errors.add('عنصر تعليمي غير صالح');
      }
      if (parseDateOnly(date) == null) errors.add('تاريخ غير صالح');
      if (minutes is! int || minutes < 1 || minutes > 480) {
        errors.add('مدة غير صالحة');
      }
      final seconds = row['durationSeconds'];
      if (seconds != null &&
          (seconds is! int ||
              seconds < 1 ||
              seconds > 28800 ||
              minutes != StudyDuration.roundedMinutes(seconds))) {
        errors.add('مدة الثواني غير صالحة');
      }
      if (row['done'] is! bool) errors.add('حالة إنجاز غير صالحة');
      if (row.containsKey('startAt') && DayPlanSchedule.start(row) == null) {
        errors.add('وقت بداية المهمة غير صالح أو لا يطابق تاريخها');
      }
      // Optional metadata is backwards compatible with existing saved plans.
      if (row.containsKey('priority') &&
          !const ['low', 'normal', 'high', 'urgent']
              .contains(row['priority'])) {
        errors.add('أولوية مهمة غير صالحة');
      }
      if (row.containsKey('notes') &&
          (row['notes'] is! String || (row['notes'] as String).length > 1000)) {
        errors.add('ملاحظات مهمة غير صالحة');
      }
    }
    return errors;
  }

  static Map<String, int> summary(List<Map<String, dynamic>> plan) {
    final done = plan.where((e) => e['done'] == true).length;
    return {
      'total': plan.length,
      'done': done,
      'remaining': plan.length - done,
      'minutes': StudyDuration.roundedMinutes(
          plan.fold<int>(0, (sum, e) => sum + StudyDuration.seconds(e))),
      'durationSeconds':
          plan.fold<int>(0, (sum, e) => sum + StudyDuration.seconds(e))
    };
  }
}
