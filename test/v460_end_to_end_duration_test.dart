import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/learning/duration_migration.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';

void main() {
  test('new curriculum nodes always store exact seconds', () {
    final oldStyle = AcademyCurriculum.create(
        id: 'x', type: 'lesson', title: 'Lesson', durationMinutes: 3);
    expect(oldStyle['durationSeconds'], 180);
    final exact = AcademyCurriculum.create(
        id: 'y', type: 'lesson', title: 'Lesson', durationSeconds: 61);
    expect(exact['durationSeconds'], 61);
    expect(exact['durationMinutes'], 2);
  });

  test('storage -> JSON export -> JSON import -> storage retains seconds', () {
    final input = <String, dynamic>{
      'id': '1',
      'minutes': 5,
      'durationSeconds': 61
    };
    final stored = DurationMigration.migrateRecord('studyTasks', input);
    final restored =
        Map<String, dynamic>.from(jsonDecode(jsonEncode(stored)) as Map);
    final again = DurationMigration.migrateRecord('studyTasks', restored);
    expect(again['durationSeconds'], 61);
    expect(again['minutes'], 2);
    expect(again, stored);
    expect(input['minutes'], 5); // No mutation of original user data.
  });

  test(
      'planner accepts legacy and seconds-only sessions, rejects conflicting minutes',
      () {
    final base = <String, dynamic>{
      'title': 'Study',
      'startsAt': '2026-11-18T10:00:00',
      'priority': 'normal'
    };
    expect(StudyPlanner.validSession({...base, 'durationMinutes': 2}), true);
    expect(StudyPlanner.validSession({...base, 'durationSeconds': 61}), true);
    expect(
        StudyPlanner.validSession(
            {...base, 'durationSeconds': 61, 'durationMinutes': 1}),
        false);
    expect(
        StudyPlanner.validSession(
            {...base, 'durationSeconds': 61, 'durationMinutes': 2}),
        true);
  });

  test(
      'settings reject invalid canonical seconds rather than silently using minutes',
      () {
    expect(
        () => DurationMigration.migrateSettings(
            {'focusSeconds': -1, 'focusMinutes': 5}),
        throwsFormatException);
    expect(
        () => DurationMigration.migrateSettings(
            {'focusSeconds': '30', 'focusMinutes': 5}),
        throwsFormatException);
    expect(
        DurationMigration.migrateSettings(
            {'focusSeconds': 61, 'focusMinutes': 5})['focusMinutes'],
        2);
  });

  test('many short tasks aggregate without per-record rounding', () {
    final records = List.generate(
        100,
        (i) => DurationMigration.migrateRecord(
            'studyTasks', {'id': '$i', 'minutes': 1, 'durationSeconds': 7}));
    final total =
        records.fold<int>(0, (sum, row) => sum + StudyDuration.seconds(row));
    expect(total, 700);
    expect(StudyDuration.roundedMinutes(total), 12);
  });
}
