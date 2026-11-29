/// Learner dashboard settings stored locally: the name shown in the welcome card and the day mode.
class DashboardSettings {
  static const key = 'stage3_dashboard_settings';
  static const modes = ['normal', 'morning', 'exam'];
  static const chartTypes = ['bars', 'line'];
  static const modeLabels = {
    'normal': 'عادي',
    'morning': 'الصباح',
    'exam': 'الاختبارات'
  };

  const DashboardSettings(
      {required this.name,
      required this.mode,
      this.phonePreview = false,
      this.weakThreshold = 60,
      this.chartType = 'bars',
      this.dayBudgetMinutes = 180,
      this.maxTasksPerDay = 10,
      this.focusMinutes = 25,
      this.breakMinutes = 5,
      this.lockLayout = false,
      this.showGoals = false,
      this.studyStartHour = 8,
      this.studyEndHour = 22,
      this.dayBudgetSeconds,
      this.focusSeconds,
      this.breakSeconds});

  final String name;
  final String mode;
  final bool phonePreview;
  final int weakThreshold;
  final String chartType;

  /// Study time the day plan may use, in minutes (30-720).
  final int dayBudgetMinutes;

  /// Most tasks due in one day before the plan is flagged (1-50).
  final int maxTasksPerDay;

  /// Length of one focus block in a Pomodoro-style split (15-60).
  final int focusMinutes;

  /// Canonical precise durations; legacy minute fields remain for old callers.
  final int? dayBudgetSeconds;
  final int? focusSeconds;
  final int? breakSeconds;
  int get exactDayBudgetSeconds => dayBudgetSeconds ?? dayBudgetMinutes * 60;
  int get exactFocusSeconds => focusSeconds ?? focusMinutes * 60;
  int get exactBreakSeconds => breakSeconds ?? breakMinutes * 60;

  /// Break between two focus blocks of the same session (3-30).
  final int breakMinutes;

  /// When true the learner cannot drag plan sessions or reorder quick shortcuts.
  final bool lockLayout;

  /// Whether the learner's measurable goals appear on the dashboard (off by default).
  final bool showGoals;

  /// Hours of the day the learner plans to study, from start (0-22) to end (1-24, after start).
  final int studyStartHour;
  final int studyEndHour;

  static int _bounded(Object? raw, int fallback, int min, int max) =>
      raw is int ? raw.clamp(min, max) : fallback;

  static DashboardSettings fromRecords(List<Map<String, dynamic>> records) {
    final record = records.isEmpty ? const <String, dynamic>{} : records.first;
    final startHour = _bounded(record['studyStartHour'], 8, 0, 22);
    final endHour = _bounded(record['studyEndHour'], 22, 1, 24);
    final rawMode = record['mode']?.toString();
    return DashboardSettings(
      name: (record['name']?.toString() ?? '').trim(),
      mode: modes.contains(rawMode) ? rawMode! : 'normal',
      phonePreview: record['phonePreview'] == true,
      weakThreshold: record['weakThreshold'] is int
          ? (record['weakThreshold'] as int).clamp(40, 80)
          : 60,
      chartType: record['chartType'] == 'line' ? 'line' : 'bars',
      dayBudgetMinutes: _bounded(record['dayBudgetMinutes'], 180, 1, 720),
      dayBudgetSeconds: _bounded(record['dayBudgetSeconds'],
          _bounded(record['dayBudgetMinutes'], 180, 1, 720) * 60, 1, 43200),
      focusSeconds: _bounded(record['focusSeconds'],
          _bounded(record['focusMinutes'], 25, 1, 60) * 60, 1, 3600),
      breakSeconds: _bounded(record['breakSeconds'],
          _bounded(record['breakMinutes'], 5, 1, 30) * 60, 1, 1800),
      maxTasksPerDay: _bounded(record['maxTasksPerDay'], 10, 1, 50),
      focusMinutes: _bounded(record['focusMinutes'], 25, 1, 60),
      breakMinutes: _bounded(record['breakMinutes'], 5, 1, 30),
      lockLayout: record['lockLayout'] == true,
      showGoals: record['showGoals'] == true,
      studyStartHour: startHour,
      studyEndHour: endHour > startHour ? endHour : startHour + 1,
    );
  }

  List<Map<String, dynamic>> toRecords() => [
        {
          'name': name,
          'mode': mode,
          'phonePreview': phonePreview,
          'weakThreshold': weakThreshold,
          'chartType': chartType,
          'dayBudgetMinutes': (exactDayBudgetSeconds + 59) ~/ 60,
          'maxTasksPerDay': maxTasksPerDay,
          'focusMinutes': (exactFocusSeconds + 59) ~/ 60,
          'breakMinutes': (exactBreakSeconds + 59) ~/ 60,
          'dayBudgetSeconds': exactDayBudgetSeconds,
          'focusSeconds': exactFocusSeconds,
          'breakSeconds': exactBreakSeconds,
          'lockLayout': lockLayout,
          'showGoals': showGoals,
          'studyStartHour': studyStartHour,
          'studyEndHour': studyEndHour,
        }
      ];

  /// Welcome line for the current mode. [todayCount] is today's planner sessions,
  /// [weakCount] is subjects below the 60% self-reported threshold.
  static String welcomeLine({
    required String name,
    required String mode,
    required int todayCount,
    required int weakCount,
  }) {
    final who = name.isEmpty ? 'مرحباً بك' : 'مرحباً، $name';
    return switch (mode) {
      'morning' => '$who. لديك $todayCount جلسة اليوم.',
      'exam' => weakCount == 0
          ? '$who. لا توجد مواد ضعيفة مسجلة.'
          : '$who. مواد تحتاج مراجعة: $weakCount.',
      _ => '$who. ابدأ من المستحقات أدناه.',
    };
  }
}
