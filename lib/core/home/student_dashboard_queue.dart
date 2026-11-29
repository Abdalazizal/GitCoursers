import '../learning/study_plan.dart';

/// Stable, read-only task queue. No storage mutations or network assumptions.
class StudentDashboardQueue {
  const StudentDashboardQueue._();

  static Map<String, int> counts(
      List<Map<String, dynamic>> tasks, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    var overdue = 0, todayCount = 0, upcoming = 0, invalid = 0, done = 0;
    for (final task in tasks) {
      if (task['done'] == true) {
        done++;
        continue;
      }
      final date = StudyPlan.parseDateOnly(task['date']);
      if (date == null) {
        invalid++;
        continue;
      }
      final days = date.difference(today).inDays;
      if (days < 0) {
        overdue++;
      } else if (days == 0) {
        todayCount++;
      } else {
        upcoming++;
      }
    }
    return {
      'overdue': overdue,
      'today': todayCount,
      'upcoming': upcoming,
      'invalid': invalid,
      'done': done
    };
  }

  /// Computes a complete overview, including workload in seconds, without
  /// modifying persisted task rows. Malformed durations are excluded.
  static Map<String, int> workload(
      List<Map<String, dynamic>> tasks, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    var totalSeconds = 0, pendingSeconds = 0, overdueSeconds = 0;
    var completed = 0, valid = 0, invalidDuration = 0;
    for (final row in tasks) {
      final rawSeconds = row['durationSeconds'];
      final rawMinutes = row['minutes'];
      final seconds = rawSeconds is int
          ? rawSeconds
          : rawMinutes is int
              ? rawMinutes * 60
              : null;
      if (seconds == null || seconds < 0 || seconds > 86400) {
        invalidDuration++;
        continue;
      }
      valid++;
      totalSeconds += seconds;
      if (row['done'] == true) {
        completed++;
      } else {
        pendingSeconds += seconds;
        final date = StudyPlan.parseDateOnly(row['date']);
        if (date != null && date.isBefore(today)) overdueSeconds += seconds;
      }
    }
    return {
      'totalSeconds': totalSeconds,
      'pendingSeconds': pendingSeconds,
      'overdueSeconds': overdueSeconds,
      'completed': completed,
      'valid': valid,
      'invalidDuration': invalidDuration,
      'completionPercent': valid == 0 ? 0 : (completed * 100 ~/ valid),
    };
  }

  /// Returns the total matching rows before pagination, for honest UI counts.
  static int matchingCount(
    List<Map<String, dynamic>> tasks, {
    required DateTime now,
    String search = '',
    String scope = 'actionable',
    String priority = 'all',
  }) =>
      select(tasks,
              now: now,
              search: search,
              scope: scope,
              priority: priority,
              limit: tasks.length)
          .length;

  static List<Map<String, dynamic>> select(
    List<Map<String, dynamic>> tasks, {
    required DateTime now,
    String search = '',
    String scope = 'actionable',
    int limit = 12,
    String priority = 'all',
    String order = 'smart',
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final query = search.trim().toLowerCase();
    final selected = <Map<String, dynamic>>[];
    for (final original in tasks) {
      if (original['done'] == true) continue;
      if (priority != 'all' &&
          original['priority'] != priority &&
          !(priority == 'normal' && original['priority'] == null)) {
        continue;
      }
      final date = StudyPlan.parseDateOnly(original['date']);
      if (date == null) {
        continue; // Corrupt records belong in the health warning.
      }
      final days = date.difference(today).inDays;
      if (scope == 'overdue' && days >= 0) continue;
      if (scope == 'today' && days != 0) continue;
      if (scope == 'week' && (days < 0 || days > 7)) continue;
      if (scope == 'actionable' && days > 7) continue;
      if (query.isNotEmpty &&
          !'${original['title'] ?? ''} ${original['notes'] ?? ''}'
              .toLowerCase()
              .contains(query)) {
        continue;
      }
      selected.add({...original});
    }
    const priorities = {'urgent': 0, 'high': 1, 'normal': 2, 'low': 3};
    selected.sort((a, b) {
      if (order == 'title') {
        final byTitle = '${a['title'] ?? ''}'.compareTo('${b['title'] ?? ''}');
        if (byTitle != 0) return byTitle;
      }
      if (order == 'date') {
        final byDate = StudyPlan.parseDateOnly(a['date'])!
            .compareTo(StudyPlan.parseDateOnly(b['date'])!);
        if (byDate != 0) return byDate;
      }
      if (order == 'priority') {
        final byPriority = (priorities[a['priority']] ?? 2)
            .compareTo(priorities[b['priority']] ?? 2);
        if (byPriority != 0) return byPriority;
      }
      final aDay = StudyPlan.parseDateOnly(a['date'])!;
      final bDay = StudyPlan.parseDateOnly(b['date'])!;
      final aDays = aDay.difference(today).inDays;
      final bDays = bDay.difference(today).inDays;
      // Overdue first, then due today, then future. Within each group: priority.
      int group(int days) => days < 0 ? 0 : (days == 0 ? 1 : 2);
      final groupOrder = group(aDays).compareTo(group(bDays));
      if (groupOrder != 0) return groupOrder;
      final priorityOrder = (priorities[a['priority']] ?? 2)
          .compareTo(priorities[b['priority']] ?? 2);
      if (priorityOrder != 0) return priorityOrder;
      final dateOrder = aDay.compareTo(bDay);
      if (dateOrder != 0) return dateOrder;
      return '${a['title'] ?? ''}'.compareTo('${b['title'] ?? ''}');
    });
    return selected.take(limit < 0 ? 0 : limit).toList();
  }
}
