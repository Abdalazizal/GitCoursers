import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/duration_migration.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_actions.dart';
import 'package:smart_horizons_academy/core/home/home_intelligence.dart';

void main() {
  test('nested journey seconds survive migration and repeat', () {
    final row = <String, dynamic>{
      'minutes': 2,
      'durationSeconds': 61,
      'steps': [
        <String, dynamic>{'minutes': 1, 'durationSeconds': 31}
      ]
    };
    final first = DurationMigration.migrateJourney(row);
    expect(first['durationSeconds'], 61);
    expect((first['steps'] as List).first['durationSeconds'], 31);
    expect(DurationMigration.migrateJourney(first), first);
  });
  test('legacy journey steps gain exact seconds', () {
    final row = DurationMigration.migrateJourney(<String, dynamic>{
      'minutes': 5,
      'steps': [
        <String, dynamic>{'minutes': 2}
      ]
    });
    expect(row['durationSeconds'], 300);
    expect((row['steps'] as List).first['durationSeconds'], 120);
  });
  test('zero-duration curriculum node remains untimed', () {
    final row = DurationMigration.migrateRecord('academy_curriculum_nodes_v1',
        <String, dynamic>{'durationSeconds': 0, 'durationMinutes': 0});
    expect(row['durationSeconds'], 0);
  });
  test('home settings preserve 61 seconds precision', () {
    final settings = HomeHub.normalizeSettings(
        <String, dynamic>{'dailyGoalSeconds': 601, 'dailyGoalMinutes': 11});
    expect(settings['dailyGoalSeconds'], 601);
    expect(settings['dailyGoalMinutes'], 11);
  });
  test('recommendation acceptance preserves non-minute durations', () {
    final plan =
        HomeRecommendationActions.acceptLesson([], row: <String, dynamic>{
      'type': 'lesson',
      'id': 'lesson-1',
      'title': 'Lesson',
      'minutes': 11,
      'durationSeconds': 601
    }, now: DateTime(2026, 11, 18));
    expect(plan.single['durationSeconds'], 601);
  });
  test('journey draft writes nested seconds', () {
    final journey = HomeJourney.draft([
      <String, dynamic>{
        'id': 'lesson-1',
        'title': 'Lesson',
        'type': 'lesson',
        'durationSeconds': 301
      }
    ], minutes: 10, now: DateTime(2026, 11, 18));
    expect((journey['steps'] as List).first['durationSeconds'], 301);
    expect(HomeJourney.validate([journey]), isEmpty);
  });
  test('exact session budget accepts 31 seconds', () {
    final blocks = HomeIntelligence.sessionPlan([
      <String, dynamic>{
        'id': 'x',
        'title': 'X',
        'type': 'lesson',
        'durationSeconds': 60
      }
    ], availableMinutes: 0, availableSeconds: 31);
    expect(blocks.single['blockSeconds'], 31);
  });
}
