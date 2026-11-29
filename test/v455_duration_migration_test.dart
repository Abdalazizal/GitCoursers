import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/duration_migration.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';
import 'package:smart_horizons_academy/core/academy/academy_lessons.dart';

void main() {
  test('old minute records migrate exactly and repeatedly', () {
    for (final collection in DurationMigration.minuteFields.keys) {
      final key = DurationMigration.minuteFields[collection]!;
      final old = <String, dynamic>{'id': 'a', key: 2};
      final migrated = DurationMigration.migrateRecord(collection, old);
      expect(migrated['durationSeconds'], 120);
      expect(DurationMigration.migrateRecord(collection, migrated), migrated);
      expect(old.containsKey('durationSeconds'), false);
    }
  });
  test('seconds survive import-like map round trip', () {
    final item = DurationMigration.migrateRecord(
        'curriculumNodes', {'durationMinutes': 2, 'durationSeconds': 61});
    expect(item['durationSeconds'], 61);
    expect(item['durationMinutes'], 2);
    expect(StudyDuration.seconds(item, minutesKey: 'durationMinutes'), 61);
  });
  test('settings migration is idempotent and preserves seconds', () {
    final first = DurationMigration.migrateSettings({
      'dayBudgetMinutes': 2,
      'focusSeconds': 61,
      'focusMinutes': 5,
      'breakMinutes': 1,
    });
    expect(first['dayBudgetSeconds'], 120);
    expect(first['focusMinutes'], 2);
    expect(first['breakSeconds'], 60);
    expect(DurationMigration.migrateSettings(first), first);
  });
  test('changing lesson seconds updates content version', () {
    final before = {
      'type': 'lesson',
      'contentVersion': 1,
      'durationMinutes': 2,
      'durationSeconds': 61
    };
    final after = {...before, 'durationSeconds': 62};
    expect(AcademyLessons.stampVersion(before, after)['contentVersion'], 2);
  });
  test('invalid explicit seconds do not silently fall back', () {
    expect(
        () => DurationMigration.migrateRecord(
            'studyTasks', {'minutes': 5, 'durationSeconds': -1}),
        throwsFormatException);
  });
}
