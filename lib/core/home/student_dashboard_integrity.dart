import '../learning/study_planner.dart';
import 'home_goals.dart';
import 'home_journey.dart';
import 'home_focus.dart';

/// Cross-tool read-only snapshot; invalid source records are reported, never fixed silently.
class StudentDashboardIntegrity {
  static Map<String, int> summarize({
    required List<Map<String, dynamic>> goals,
    required List<Map<String, dynamic>> journeys,
    required List<Map<String, dynamic>> sessions,
    required List<Map<String, dynamic>> focus,
    required List<Map<String, dynamic>> tasks,
    required DateTime now,
  }) {
    final goalIds =
        goals.where((g) => g['id'] is String).map((g) => g['id']).toSet();
    final taskIds =
        tasks.where((t) => t['id'] is String).map((t) => t['id']).toSet();
    var brokenLinks = 0;
    var stepsDone = 0;
    var stepsTotal = 0;
    for (final journey in journeys) {
      if (journey['goalId'] != null && !goalIds.contains(journey['goalId'])) {
        brokenLinks++;
      }
      if (journey['planTaskId'] != null &&
          !taskIds.contains(journey['planTaskId'])) {
        brokenLinks++;
      }
      final steps = journey['steps'];
      if (steps is List) {
        for (final step in steps) {
          if (step is Map && step['done'] is bool) {
            stepsTotal++;
            if (step['done'] == true) stepsDone++;
          }
        }
      }
    }
    var upcoming = 0;
    var overdue = 0;
    for (final session in sessions) {
      if (!StudyPlanner.validSession(session) ||
          session['done'] == true ||
          session['cancelled'] == true) {
        continue;
      }
      final start = StudyPlanner.parseTime(session['startsAt'])!;
      if (start.isBefore(now)) {
        overdue++;
      } else if (start.isBefore(now.add(const Duration(days: 7)))) {
        upcoming++;
      }
    }
    var focusSeconds = 0;
    for (final record in focus) {
      final seconds = record['seconds'];
      if (seconds is int &&
          seconds > 0 &&
          seconds <= 86400 &&
          DateTime.tryParse(record['endedAt']?.toString() ?? '') != null) {
        focusSeconds += seconds;
      }
    }
    return {
      'activeGoals': goals.where((g) => g['archived'] != true).length,
      'journeys': journeys.length,
      'journeyStepsDone': stepsDone,
      'journeyStepsTotal': stepsTotal,
      'upcomingSessions': upcoming,
      'pastSessions': overdue,
      'focusSeconds': focusSeconds,
      'brokenLinks': brokenLinks,
      'invalidGoals': HomeGoals.validate(goals).length,
      'invalidJourneys': HomeJourney.validate(journeys).length,
      'invalidFocus': HomeFocus.validateHistory(focus).length,
      'invalidSessions':
          sessions.where((s) => !StudyPlanner.validSession(s)).length,
    };
  }
}
