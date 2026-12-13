/// What the user asked the on-device assistant to do, after the Arabic
/// sentence was understood. Pure data: nothing here reads or writes storage.
enum AssistantIntent {
  help,
  undo,
  briefing,
  addTask,
  completeTask,
  postponeTask,
  deleteTask,
  addEvent,
  moveEvent,
  cancelEvent,
  addNote,
  addGoal,
  startFocus,
  search,
  navigate,
  setTheme,
  textSize,

  /// Grades, permissions and accounts are never changed from a sentence.
  restricted,
  unknown,
}

enum BriefingPeriod { today, tomorrow, week, overdue }

class AssistantCommand {
  const AssistantCommand({
    required this.intent,
    required this.text,
    this.title = '',
    this.body = '',
    this.date,
    this.minuteOfDay,
    this.durationMinutes,
    this.repeat = 'none',
    this.reminderMinutes,
    this.eventType = 'other',
    this.priority,
    this.goalMetric,
    this.goalTarget,
    this.themeMode,
    this.textStep = 0,
    this.period = BriefingPeriod.today,
    this.reason = '',
    this.targetId,
  });

  final AssistantIntent intent;

  /// The sentence exactly as the user typed or dictated it.
  final String text;

  /// Subject of the command: a task, event, note or goal title, a search
  /// query, or the name of a screen to open.
  final String title;

  /// Full note text, line breaks kept.
  final String body;

  /// Local calendar day (time part is zero), if the sentence named one.
  final DateTime? date;

  /// Minutes after midnight, if the sentence named a time.
  final int? minuteOfDay;
  final int? durationMinutes;

  /// none / daily / weekly / monthly, as in AcademicCalendar.repeats.
  final String repeat;

  /// One of CalendarReminderRules.choices (0, 5, 15, 30, 60, 1440).
  final int? reminderMinutes;

  /// study / exam / project / meeting / other, as in AcademicCalendar.types.
  final String eventType;

  /// normal / high / urgent when the sentence said so.
  final String? priority;

  /// Key of HomeGoals.metrics.
  final String? goalMetric;
  final int? goalTarget;

  /// dark / light / system.
  final String? themeMode;

  /// +1 larger text, -1 smaller text.
  final int textStep;
  final BriefingPeriod period;

  /// Why a task is postponed ("لأن ..."), if given.
  final String reason;

  /// The exact record chosen by the user when several matched.
  final String? targetId;

  /// Start as a local date and time, when both are known.
  DateTime? get startsAt {
    final d = date;
    final m = minuteOfDay;
    if (d == null || m == null) return null;
    return DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
  }

  static const _keep = Object();

  AssistantCommand copyWith({
    AssistantIntent? intent,
    String? title,
    String? body,
    Object? date = _keep,
    Object? minuteOfDay = _keep,
    Object? durationMinutes = _keep,
    String? repeat,
    Object? reminderMinutes = _keep,
    String? eventType,
    Object? targetId = _keep,
    String? reason,
    Object? goalTarget = _keep,
    String? goalMetric,
  }) =>
      AssistantCommand(
        intent: intent ?? this.intent,
        text: text,
        title: title ?? this.title,
        body: body ?? this.body,
        date: identical(date, _keep) ? this.date : date as DateTime?,
        minuteOfDay: identical(minuteOfDay, _keep)
            ? this.minuteOfDay
            : minuteOfDay as int?,
        durationMinutes: identical(durationMinutes, _keep)
            ? this.durationMinutes
            : durationMinutes as int?,
        repeat: repeat ?? this.repeat,
        reminderMinutes: identical(reminderMinutes, _keep)
            ? this.reminderMinutes
            : reminderMinutes as int?,
        eventType: eventType ?? this.eventType,
        priority: priority,
        goalMetric: goalMetric ?? this.goalMetric,
        goalTarget:
            identical(goalTarget, _keep) ? this.goalTarget : goalTarget as int?,
        themeMode: themeMode,
        textStep: textStep,
        period: period,
        reason: reason ?? this.reason,
        targetId:
            identical(targetId, _keep) ? this.targetId : targetId as String?,
      );

  @override
  String toString() => 'AssistantCommand($intent, title: $title, date: $date, '
      'minute: $minuteOfDay, duration: $durationMinutes, repeat: $repeat, '
      'reminder: $reminderMinutes, type: $eventType)';
}
