import '../learning/study_planner.dart';

/// Read-only operational snapshot for the student dashboard. No demo records.
class StudentDashboardOperations {
  static Map<String, int> summarize({
    required List<Map<String, dynamic>> goals,
    required List<Map<String, dynamic>> journeys,
    required List<Map<String, dynamic>> sessions,
    required List<Map<String, dynamic>> focus,
    required DateTime now,
  }) {
    var activeGoals = 0, openJourneys = 0, remainingSteps = 0;
    var upcomingSessions = 0, overdueSessions = 0, focusSeconds = 0;
    var invalidRecords = 0;
    for (final goal in goals) {
      if (goal['id'] is! String || goal['title'] is! String) {
        invalidRecords++;
        continue;
      }
      if (goal['archived'] != true) activeGoals++;
    }
    for (final journey in journeys) {
      final steps = journey['steps'];
      if (journey['id'] is! String || steps is! List) {
        invalidRecords++;
        continue;
      }
      var remaining = 0;
      for (final step in steps) {
        if (step is! Map || step['done'] is! bool) {
          invalidRecords++;
          continue;
        }
        if (step['done'] == false) remaining++;
      }
      if (remaining > 0) openJourneys++;
      remainingSteps += remaining;
    }
    for (final session in sessions) {
      if (!StudyPlanner.validSession(session)) {
        invalidRecords++;
        continue;
      }
      if (session['done'] == true || session['status'] == 'cancelled') continue;
      final start = StudyPlanner.parseTime(session['startsAt'])!;
      if (start.isBefore(now)) {
        overdueSessions++;
      } else if (!start.isAfter(now.add(const Duration(days: 7)))) {
        upcomingSessions++;
      }
    }
    for (final record in focus) {
      final seconds = record['seconds'];
      if (seconds is! int || seconds < 1 || seconds > 86400) {
        invalidRecords++;
        continue;
      }
      focusSeconds += seconds;
    }
    return {
      'activeGoals': activeGoals,
      'openJourneys': openJourneys,
      'remainingSteps': remainingSteps,
      'upcomingSessions': upcomingSessions,
      'overdueSessions': overdueSessions,
      'focusMinutes': focusSeconds ~/ 60,
      'invalidRecords': invalidRecords,
    };
  }
}
