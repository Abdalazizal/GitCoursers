import 'home_hub.dart';

/// Measurable user goals. Measurements use recorded events, never guessed mastery.
/// Previous records without a completion timestamp are not counted retroactively.
class HomeGoals {
  static const key = 'home_learning_goals_v1';
  static const metrics = <String, String>{
    'tasks': 'مهام منجزة',
    'lessons': 'عناصر تعليمية مكتملة',
    'focus_minutes': 'دقائق تركيز مسجلة',
    'assessments': 'تقييمات ذاتية مسجلة',
    'journey_steps': 'خطوات رحلات مكتملة مرتبطة بالهدف',
  };

  static List<String> validate(List<Map<String, dynamic>> rows) {
    final errors = <String>[];
    final seen = <String>{};
    for (final goal in rows) {
      final id = goal['id'];
      final title = goal['title'];
      final target = goal['target'];
      final start = HomeHub.validDate(goal['startDate']);
      final end = HomeHub.validDate(goal['dueDate']);
      if (id is! String || id.trim().isEmpty || !seen.add(id)) {
        errors.add('معرّف هدف مفقود أو مكرر');
      }
      if (title is! String || title.trim().isEmpty || title.length > 140) {
        errors.add('عنوان هدف غير صالح');
      }
      if (!metrics.containsKey(goal['metric'])) {
        errors.add('مقياس هدف غير معروف');
      }
      if (target is! int || target < 1 || target > 100000) {
        errors.add('قيمة هدف خارج النطاق');
      }
      if (start == null || end == null || end.isBefore(start)) {
        errors.add('فترة الهدف غير صالحة');
      }
      if (goal['archived'] != null && goal['archived'] is! bool) {
        errors.add('حالة أرشفة غير صالحة');
      }
    }
    return errors;
  }

  static List<Map<String, dynamic>> add(
    List<Map<String, dynamic>> current, {
    required String id,
    required String title,
    required String metric,
    required int target,
    required DateTime start,
    required DateTime due,
  }) {
    final draft = [
      for (final goal in current) Map<String, dynamic>.from(goal),
      {
        'id': id,
        'title': title.trim(),
        'metric': metric,
        'target': target,
        'startDate': HomeHub.day(start),
        'dueDate': HomeHub.day(due),
        'archived': false,
      }
    ];
    final issues = validate(draft);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return draft;
  }

  /// Update a measurable goal without changing its identity or history.
  static List<Map<String, dynamic>> update(
      List<Map<String, dynamic>> current, String id,
      {required String title,
      required String metric,
      required int target,
      required DateTime start,
      required DateTime due}) {
    if (!current.any((g) => g['id'] == id)) {
      throw const FormatException('Goal not found');
    }
    final updated = [
      for (final g in current)
        if (g['id'] == id)
          <String, dynamic>{
            ...g,
            'title': title.trim(),
            'metric': metric,
            'target': target,
            'startDate': HomeHub.day(start),
            'dueDate': HomeHub.day(due)
          }
        else
          Map<String, dynamic>.from(g)
    ];
    final errors = validate(updated);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return updated;
  }

  static List<Map<String, dynamic>> delete(
      List<Map<String, dynamic>> current, String id) {
    if (!current.any((g) => g['id'] == id)) {
      throw const FormatException('Goal not found');
    }
    return [
      for (final g in current)
        if (g['id'] != id) Map<String, dynamic>.from(g)
    ];
  }

  static List<Map<String, dynamic>> archive(
      List<Map<String, dynamic>> current, String id, bool archived) {
    if (!current.any((e) => e['id'] == id)) {
      throw const FormatException('Goal not found');
    }
    final updated = [
      for (final e in current)
        e['id'] == id
            ? {...e, 'archived': archived}
            : Map<String, dynamic>.from(e)
    ];
    final issues = validate(updated);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return updated;
  }

  static bool _within(Object? raw, DateTime start, DateTime end) {
    final instant = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (instant == null) return false;
    final date = DateTime(instant.year, instant.month, instant.day);
    return !date.isBefore(start) && !date.isAfter(end);
  }

  static Map<String, dynamic> measure(
    Map<String, dynamic> goal, {
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> focus,
    required List<Map<String, dynamic>> assessments,
    List<Map<String, dynamic>> journeys = const [],
    required DateTime now,
  }) {
    final errors = validate([goal]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final start = HomeHub.validDate(goal['startDate'])!;
    final due = HomeHub.validDate(goal['dueDate'])!;
    final today = DateTime(now.year, now.month, now.day);
    final upper = today.isBefore(due) ? today : due;
    final target = goal['target'] as int;
    var completed = 0;
    if (!upper.isBefore(start)) {
      switch (goal['metric']) {
        case 'journey_steps':
          final counted = <String>{};
          for (final journey in journeys) {
            if (journey['goalId'] != goal['id'] || journey['steps'] is! List) {
              continue;
            }
            for (final raw in journey['steps'] as List) {
              if (raw is! Map ||
                  raw['done'] != true ||
                  !_within(raw['completedAt'], start, upper)) {
                continue;
              }
              counted.add('${journey['id']}:${raw['id']}');
            }
          }
          completed = counted.length;
          break;
        case 'tasks':
          completed = tasks
              .where((e) =>
                  e['done'] == true && _within(e['completedAt'], start, upper))
              .length;
          break;
        case 'lessons':
          completed = progress
              .where((e) =>
                  e['status'] == 2 &&
                  _within(e['completedAt'] ?? e['updatedAt'], start, upper))
              .length;
          break;
        case 'assessments':
          completed = assessments
              .where((e) => _within(e['completedAt'], start, upper))
              .length;
          break;
        case 'focus_minutes':
          final seconds = focus.fold<int>(
              0,
              (sum, row) =>
                  sum +
                  (_within(row['endedAt'], start, upper) &&
                          row['seconds'] is int &&
                          row['seconds'] > 0
                      ? row['seconds'] as int
                      : 0));
          completed = seconds ~/ 60;
          break;
      }
    }
    final elapsedDays = today.isBefore(start)
        ? 0
        : (today.isAfter(due) ? due : today).difference(start).inDays + 1;
    final totalDays = due.difference(start).inDays + 1;
    final projected = elapsedDays < 3 || completed == 0
        ? null
        : (completed / elapsedDays * totalDays).round();
    final risk = projected != null &&
        today.isBefore(due) &&
        completed < target &&
        projected < target;
    return {
      'current': completed,
      'target': target,
      'remaining': (target - completed).clamp(0, target).toInt(),
      'ratio': (completed / target).clamp(0.0, 1.0).toDouble(),
      'daysLeft':
          (due.difference(today).inDays + 1).clamp(0, totalDays).toInt(),
      'elapsedDays': elapsedDays,
      'projected': projected,
      'atRisk': risk,
      'complete': completed >= target,
      'overdue': today.isAfter(due) && completed < target,
    };
  }
}
