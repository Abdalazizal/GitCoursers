import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';

void main() {
  final now = DateTime.utc(2026, 11, 18);
  Map<String, dynamic> valid() => {
        'id': 'j1',
        'title': 'رحلة',
        'date': '2026-11-18',
        'createdAt': now.toIso8601String(),
        'minutes': 10,
        'durationSeconds': 600,
        'steps': [
          <String, dynamic>{
            'id': 's1',
            'title': 'درس',
            'type': 'lesson',
            'sourceId': 'l1',
            'minutes': 5,
            'durationSeconds': 300,
            'done': false,
          }
        ],
      };

  test('non-string keys in persisted steps return errors, not cast crashes',
      () {
    final damaged = {
      ...valid(),
      'steps': [
        <dynamic, dynamic>{
          7: 'unexpected',
          'id': 's1',
          'minutes': 5,
        }
      ]
    };
    expect(HomeJourney.validate([damaged]), isNotEmpty);
    expect(() => HomeJourney.setStep([damaged], 'j1', 's1', true, now),
        throwsFormatException);
  });

  test('uncompleted steps cannot retain completion timestamps', () {
    final damaged = valid();
    (damaged['steps'] as List).first['completedAt'] = now.toIso8601String();
    expect(HomeJourney.validate([damaged]),
        contains('خطوة غير مكتملة تحمل وقت إنجاز'));
  });

  test('completed steps can be reset without mutating the original', () {
    final initial = [valid()];
    final completed = HomeJourney.setStep(initial, 'j1', 's1', true, now);
    final reset = HomeJourney.setStep(completed, 'j1', 's1', false, now);
    expect(HomeJourney.validate(reset), isEmpty);
    expect(
        ((reset.single['steps'] as List).single as Map)['completedAt'], isNull);
    expect(((completed.single['steps'] as List).single as Map)['done'], true);
  });

  test('goal linking rejects whitespace-padded identifiers', () {
    expect(() => HomeJourney.linkGoal([valid()], 'j1', ' g1 '),
        throwsFormatException);
  });
}
