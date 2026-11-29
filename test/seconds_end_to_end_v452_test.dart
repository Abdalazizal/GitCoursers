import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';
import 'package:smart_horizons_academy/core/academy/academy_duration.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';

void main() {
  test('calendar session preserves 75 seconds, with compatible minutes', () {
    final start = DateTime(2026, 11, 18, 12);
    final item = <String, dynamic>{
      'title': 'درس قصير',
      'startsAt': start.toIso8601String(),
      'durationSeconds': 75,
      'durationMinutes': 2,
      'priority': 'normal',
    };
    expect(StudyPlanner.validSession(item), isTrue);
    expect(StudyDuration.seconds(item, minutesKey: 'durationMinutes'), 75);
    expect(
        StudyPlanner.reminders([item], start.add(const Duration(seconds: 76))),
        isEmpty);
    expect(
        StudyPlanner.reminders([item], start.add(const Duration(seconds: 74))),
        hasLength(1));
    expect(StudyPlanner.validSession({...item, 'durationMinutes': 1}), isFalse);
  });

  test('curriculum exact seconds and legacy fallback', () {
    expect(
        AcademyDuration.seconds({'durationSeconds': 75, 'durationMinutes': 2}),
        75);
    expect(AcademyDuration.seconds({'durationMinutes': 2}), 120);
    final item = AcademyCurriculum.create(
        id: 'f', type: 'field', title: 'مجال', durationSeconds: 75);
    expect(item['durationMinutes'], 2);
    expect(item['durationSeconds'], 75);
    expect(AcademyCurriculum.validateNodes([item]), isEmpty);
    expect(
        AcademyCurriculum.validateNodes([
          {...item, 'durationMinutes': 1}
        ]),
        isNotEmpty);
    final encoded = AcademyCurriculum.exportBundle([item], []);
    final decoded = AcademyCurriculum.readBundle(encoded);
    expect(decoded.nodes.single['durationSeconds'], 75);
  });
}
