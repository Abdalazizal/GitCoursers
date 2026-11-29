import 'study_duration.dart';

/// Explicit, idempotent migrations for known time-bearing record collections.
/// Other numeric fields (timestamps, IDs, dates and percentages) are untouched.
class DurationMigration {
  static const minuteFields = <String, String>{
    'studyTasks': 'minutes',
    'plannerSessions': 'durationMinutes',
    'curriculumNodes': 'durationMinutes',
    'learningRecommendations': 'minutes',
    'stage3_study_plan': 'minutes',
    'stage3_planner_sessions': 'durationMinutes',
    'academy_curriculum_nodes_v1': 'durationMinutes',
    'studyTasks_v1': 'minutes',
    'plannerSessions_v1': 'durationMinutes',
  };

  /// Only collections with an established duration schema are migrated.
  /// A missing duration is allowed for untimed curriculum nodes.
  static bool supports(String key) =>
      minuteFields.containsKey(key) ||
      key == 'stage3_planner_settings' ||
      key == 'home_daily_journeys_v1' ||
      key == 'home_hub_settings_v1';

  static List<Map<String, dynamic>> normalizeForStorage(
      String key, List<Map<String, dynamic>> records) {
    if (key == 'home_daily_journeys_v1') {
      return records.map(migrateJourney).toList();
    }
    if (key == 'home_hub_settings_v1') {
      return records.map(migrateHomeSettings).toList();
    }
    if (key == 'stage3_planner_settings') {
      return records.map(migrateSettings).toList();
    }
    if (!minuteFields.containsKey(key)) return records;
    return migrateCollection(key, records);
  }

  static Map<String, dynamic> migrateRecord(
      String collection, Map<String, dynamic> record) {
    final minuteKey = minuteFields[collection];
    if (minuteKey == null) return Map<String, dynamic>.from(record);
    final rawSeconds = record['durationSeconds'];
    if (rawSeconds != null && (rawSeconds is! int || rawSeconds < 0)) {
      throw FormatException('Invalid durationSeconds in $collection');
    }
    if (rawSeconds == null &&
        record[minuteKey] != null &&
        (record[minuteKey] is! int || (record[minuteKey] as int) < 0)) {
      throw FormatException('Invalid $minuteKey in $collection');
    }
    if (rawSeconds == 0 ||
        (rawSeconds == null &&
            (record[minuteKey] is! int || (record[minuteKey] as int) == 0))) {
      // Non-timed records in a mixed collection are preserved unchanged.
      return Map<String, dynamic>.from(record);
    }
    // Never silently accept a conflicting legacy duration: canonical seconds
    // take precedence and the compatibility value is regenerated.
    return StudyDuration.normalized(record, minutesKey: minuteKey);
  }

  static List<Map<String, dynamic>> migrateCollection(
          String collection, List<Map<String, dynamic>> records) =>
      records.map((r) => migrateRecord(collection, r)).toList();

  /// Journeys store nested steps; migrate both budget and individual steps.
  /// Existing exact seconds are authoritative. Untimed steps remain untouched.
  static Map<String, dynamic> migrateJourney(Map<String, dynamic> row) {
    final next = _normalizeOptionalDuration(row, 'minutes');
    final steps = next['steps'];
    if (steps is List) {
      next['steps'] = steps.map((step) {
        if (step is! Map) throw const FormatException('Invalid journey step');
        return _normalizeOptionalDuration(
            Map<String, dynamic>.from(step), 'minutes');
      }).toList();
    }
    return next;
  }

  static Map<String, dynamic> migrateHomeSettings(Map<String, dynamic> row) {
    final next = Map<String, dynamic>.from(row);
    final seconds = next['dailyGoalSeconds'];
    final minutes = next['dailyGoalMinutes'];
    if (seconds != null) {
      if (seconds is! int || seconds < 1 || seconds > 28800) {
        throw const FormatException('Invalid home dailyGoalSeconds');
      }
      next['dailyGoalMinutes'] = StudyDuration.roundedMinutes(seconds);
    } else if (minutes is int && minutes > 0 && minutes <= 480) {
      next['dailyGoalSeconds'] = minutes * 60;
    }
    return next;
  }

  static Map<String, dynamic> _normalizeOptionalDuration(
      Map<String, dynamic> row, String minuteKey) {
    final seconds = row['durationSeconds'];
    final minutes = row[minuteKey];
    if (seconds != null) {
      if (seconds is! int || seconds < 0) {
        throw const FormatException('Invalid exact duration');
      }
      return {...row, minuteKey: StudyDuration.roundedMinutes(seconds)};
    }
    if (minutes == null) return Map<String, dynamic>.from(row);
    if (minutes is! int || minutes < 0) {
      throw const FormatException('Invalid legacy duration');
    }
    return {...row, 'durationSeconds': minutes * 60};
  }

  /// Convert a settings record without changing user preferences.
  static Map<String, dynamic> migrateSettings(Map<String, dynamic> record) {
    final next = Map<String, dynamic>.from(record);
    for (final pair in <(String, String)>[
      ('dayBudgetSeconds', 'dayBudgetMinutes'),
      ('focusSeconds', 'focusMinutes'),
      ('breakSeconds', 'breakMinutes'),
      ('longBreakSeconds', 'longBreakMinutes'),
      ('sessionSeconds', 'sessionMinutes'),
      ('dailyGoalSeconds', 'dailyGoalMinutes'),
    ]) {
      final exact = next[pair.$1];
      final legacy = next[pair.$2];
      if (exact != null) {
        if (exact is! int || exact <= 0) {
          throw FormatException('Invalid ${pair.$1} in planner settings');
        }
        next[pair.$2] = StudyDuration.roundedMinutes(exact);
      } else if (legacy != null) {
        if (legacy is! int || legacy <= 0) {
          throw FormatException('Invalid ${pair.$2} in planner settings');
        }
        next[pair.$1] = legacy * 60;
      }
    }
    return next;
  }
}
