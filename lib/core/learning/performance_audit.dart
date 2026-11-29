/// Independent audit of filtered performance datasets. Read-only by design.
/// The dashboard can show the findings without altering original records.
class PerformanceAudit {
  static DateTime? _date(Object? v) => DateTime.tryParse(v?.toString() ?? '');

  static Map<String, int> inspect({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> lessons,
    required List<Map<String, dynamic>> assessments,
    required DateTime start,
    required DateTime end,
  }) {
    if (!end.isAfter(start)) throw ArgumentError('End must follow start');
    final seen = <String>{};
    var duplicates = 0;
    var invalidTaskDates = 0;
    var completedWithoutTime = 0;
    var invalidLessonTimes = 0;
    var invalidAssessmentTimes = 0;
    var invalidAssessmentScores = 0;
    var outOfWindow = 0;
    var validEvents = 0;
    void event(Object? raw, {required bool valid}) {
      final date = _date(raw);
      if (date == null || !valid) return;
      if (date.isBefore(start) || date.isAfter(end)) {
        outOfWindow++;
      } else {
        validEvents++;
      }
    }

    for (final row in tasks) {
      final id = row['id']?.toString();
      if (id != null && id.isNotEmpty && !seen.add('task:$id')) duplicates++;
      if (_date(row['date']) == null) invalidTaskDates++;
      if (row['done'] == true) {
        if (_date(row['completedAt']) == null) completedWithoutTime++;
        event(row['completedAt'], valid: true);
      }
    }
    for (final row in lessons) {
      final id = row['nodeId']?.toString() ?? row['id']?.toString();
      if (id != null && id.isNotEmpty && !seen.add('lesson:$id')) duplicates++;
      if (row['status'] == 2) {
        if (_date(row['completedAt']) == null) invalidLessonTimes++;
        event(row['completedAt'], valid: true);
      }
    }
    for (final row in assessments) {
      final id = row['id']?.toString();
      if (id != null && id.isNotEmpty && !seen.add('assessment:$id')) {
        duplicates++;
      }
      if (_date(row['completedAt']) == null) invalidAssessmentTimes++;
      final score = row['percent'];
      if (score != null &&
          (score is! num || !score.isFinite || score < 0 || score > 100)) {
        invalidAssessmentScores++;
      }
      event(row['completedAt'], valid: true);
    }
    return {
      'taskRecords': tasks.length,
      'lessonRecords': lessons.length,
      'assessmentRecords': assessments.length,
      'duplicateIds': duplicates,
      'invalidTaskDates': invalidTaskDates,
      'completedWithoutTime': completedWithoutTime,
      'invalidLessonTimes': invalidLessonTimes,
      'invalidAssessmentTimes': invalidAssessmentTimes,
      'invalidAssessmentScores': invalidAssessmentScores,
      'eventsInsideWindow': validEvents,
      'eventsOutsideWindow': outOfWindow,
    };
  }

  static int issues(Map<String, int> audit) =>
      (audit['duplicateIds'] ?? 0) +
      (audit['invalidTaskDates'] ?? 0) +
      (audit['completedWithoutTime'] ?? 0) +
      (audit['invalidLessonTimes'] ?? 0) +
      (audit['invalidAssessmentTimes'] ?? 0) +
      (audit['invalidAssessmentScores'] ?? 0);

  static String csv(
      {required DateTime start,
      required DateTime end,
      required Map<String, int> audit}) {
    final lines = <String>[
      'metric,value',
      'window_start,${start.toIso8601String()}',
      'window_end,${end.toIso8601String()}'
    ];
    for (final key in audit.keys.toList()..sort()) {
      lines.add('$key,${audit[key]}');
    }
    lines.add('total_issues,${issues(audit)}');
    return '\uFEFF${lines.join('\r\n')}\r\n';
  }
}
