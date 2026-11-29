import '../home/home_focus.dart';
import 'study_duration.dart';
import 'study_plan.dart';

/// Evidence-based reconciliation: only explicitly linked, completed foreground
/// focus sessions count as actual study time. No inference from task completion.
class DayPlanFocusReconciliation {
  static Map<String, dynamic> analyze(
    List<Map<String, dynamic>> tasks,
    List<Map<String, dynamic>> history, {
    required DateTime day,
    DateTime? referenceNow,
  }) {
    final date = '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final dayTasks = tasks.where((t) => t['date'] == date).toList();
    final ids = <String>{};
    final duplicates = <String>{};
    for (final task in tasks) {
      final id = task['id']?.toString() ?? '';
      if (id.isEmpty || !ids.add(id)) duplicates.add(id);
    }
    final validIds = ids.difference(duplicates);
    final actual = <String, int>{};
    final sessionIds = <String>{};
    var invalidSessions = 0;
    var duplicateSessions = 0;
    var unlinkedSessions = 0;
    var outOfDaySessions = 0;
    var uncertainMidnightSessions = 0;
    var futureSessions = 0;
    final now = referenceNow ?? DateTime.now();
    for (final row in history) {
      final id = row['id']?.toString() ?? '';
      if (id.isEmpty || !sessionIds.add(id)) {
        duplicateSessions++;
        continue;
      }
      final seconds = row['seconds'];
      final ended =
          DateTime.tryParse(row['endedAt']?.toString() ?? '')?.toLocal();
      if (seconds is! int || seconds < 1 || seconds > 86400 || ended == null) {
        invalidSessions++;
        continue;
      }
      if (ended.isAfter(now.add(const Duration(minutes: 5)))) {
        futureSessions++;
        continue;
      }
      final hasIntervals = row.containsKey('intervals');
      if (hasIntervals && HomeFocus.validateIntervals(row).isNotEmpty) {
        invalidSessions++;
        continue;
      }
      final segments = HomeFocus.intervals(row);
      final possibleStart = ended.subtract(Duration(seconds: seconds));
      if (!hasIntervals &&
          (possibleStart.year != ended.year ||
              possibleStart.month != ended.month ||
              possibleStart.day != ended.day)) {
        // Focus history records an end and a total, not an uninterrupted
        // start/end interval. Pauses make proportional allocation unsafe.
        uncertainMidnightSessions++;
      }
      final taskId = row['taskId'];
      if (taskId is! String || !validIds.contains(taskId)) {
        unlinkedSessions++;
        continue;
      }
      final endedDate = '${ended.year.toString().padLeft(4, '0')}-'
          '${ended.month.toString().padLeft(2, '0')}-'
          '${ended.day.toString().padLeft(2, '0')}';
      if (hasIntervals) {
        final dayStart = DateTime(day.year, day.month, day.day);
        final dayEnd = DateTime(day.year, day.month, day.day + 1);
        var allocated = 0;
        for (final segment in segments) {
          final start = DateTime.parse(segment['start'].toString()).toLocal();
          final end = DateTime.parse(segment['end'].toString()).toLocal();
          final overlapStart = start.isAfter(dayStart) ? start : dayStart;
          final overlapEnd = end.isBefore(dayEnd) ? end : dayEnd;
          if (overlapEnd.isAfter(overlapStart)) {
            allocated += overlapEnd.difference(overlapStart).inSeconds;
          }
        }
        if (allocated == 0) {
          outOfDaySessions++;
          continue;
        }
        actual[taskId] = (actual[taskId] ?? 0) + allocated;
      } else {
        if (endedDate != date) {
          outOfDaySessions++;
          continue;
        }
        actual[taskId] = (actual[taskId] ?? 0) + seconds;
      }
    }
    final rows = <Map<String, dynamic>>[];
    var plannedSeconds = 0;
    var actualSeconds = 0;
    var completed = 0;
    var withoutEvidence = 0;
    for (final task in dayTasks) {
      final id = task['id']?.toString() ?? '';
      final planned = StudyDuration.seconds(task);
      final recorded = validIds.contains(id) ? (actual[id] ?? 0) : 0;
      plannedSeconds += planned;
      actualSeconds += recorded;
      if (task['done'] == true) completed++;
      if (recorded == 0) withoutEvidence++;
      rows.add({
        'id': id,
        'title': task['title']?.toString() ?? '',
        'plannedSeconds': planned,
        'actualSeconds': recorded,
        'differenceSeconds': recorded - planned,
        'done': task['done'] == true,
        'hasFocusEvidence': recorded > 0,
        'ambiguousId': duplicates.contains(id),
      });
    }
    return {
      'date': date,
      'total': dayTasks.length,
      'completed': completed,
      'plannedSeconds': plannedSeconds,
      'actualSeconds': actualSeconds,
      'differenceSeconds': actualSeconds - plannedSeconds,
      'withoutEvidence': withoutEvidence,
      'duplicateTaskIds': duplicates.length,
      'duplicateSessions': duplicateSessions,
      'invalidSessions': invalidSessions,
      'unlinkedSessions': unlinkedSessions,
      'outOfDaySessions': outOfDaySessions,
      'uncertainMidnightSessions': uncertainMidnightSessions,
      'futureSessions': futureSessions,
      'invalidPlanRows': StudyPlan.validate(tasks).length,
      'tasks': rows,
    };
  }
}
