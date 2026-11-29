import 'study_duration.dart';

/// Checks today's agenda against the learner's time budget and task cap, and splits each session
/// into Pomodoro-style focus blocks. Pure arithmetic over the agenda and settings; nothing is stored.
class DayPlanBudget {
  static Map<String, dynamic> evaluate({
    required List<Map<String, dynamic>> agenda,
    required int taskCount,
    required int budgetMinutes,
    required int maxTasks,
    required int focusMinutes,
    required int breakMinutes,
    int? budgetSeconds,
    int? focusSeconds,
    int? breakSeconds,
  }) {
    final exactFocus =
        focusSeconds ?? (focusMinutes < 1 ? 1 : focusMinutes) * 60;
    final exactBreak = breakSeconds ?? breakMinutes * 60;
    final exactBudget = budgetSeconds ?? budgetMinutes * 60;
    if (exactFocus < 1 || exactBreak < 0 || exactBudget < 1) {
      throw const FormatException('Invalid precise budget settings');
    }
    var plannedSeconds = 0;
    var blocks = 0;
    var breaks = 0;
    for (final session in agenda) {
      final seconds =
          StudyDuration.seconds(session, minutesKey: 'durationMinutes');
      if (seconds <= 0) continue;
      final count = (seconds + exactFocus - 1) ~/ exactFocus;
      plannedSeconds += seconds;
      blocks += count;
      breaks += (count - 1) * exactBreak;
    }
    return {
      'plannedMinutes': StudyDuration.roundedMinutes(plannedSeconds),
      'plannedSeconds': plannedSeconds,
      'overBudgetSeconds':
          plannedSeconds > exactBudget ? plannedSeconds - exactBudget : 0,
      'budgetMinutes': StudyDuration.roundedMinutes(exactBudget),
      'budgetSeconds': exactBudget,
      'overBudgetMinutes': StudyDuration.roundedMinutes(
          plannedSeconds > exactBudget ? plannedSeconds - exactBudget : 0),
      'taskCount': taskCount,
      'maxTasks': maxTasks,
      'overCap': taskCount > maxTasks,
      'focusBlocks': blocks,
      'breakMinutes': StudyDuration.roundedMinutes(breaks),
      'breakSeconds': breaks,
    };
  }
}
