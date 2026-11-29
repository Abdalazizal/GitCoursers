import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';

void main() {
  final original = <Map<String, dynamic>>[
    {
      'id': 'journey_1',
      'title': 'الأصل',
      'date': '2026-11-18',
      'createdAt': '2026-11-18T08:00:00Z',
      'minutes': 60,
      'durationSeconds': 3600,
      'steps': <Map<String, dynamic>>[
        {
          'id': 'step_1',
          'title': 'درس',
          'type': 'lesson',
          'sourceId': 'lesson_1',
          'minutes': 30,
          'durationSeconds': 1800,
          'done': true,
          'completedAt': '2026-11-18T08:30:00Z'
        },
      ],
    },
  ];

  test('rename and exact-second budget retain completed steps', () {
    final changed = HomeJourney.updateDetails(original, 'journey_1',
        title: ' رحلة مراجعة ', budgetSeconds: 3601);
    expect(changed.single['title'], 'رحلة مراجعة');
    expect(changed.single['durationSeconds'], 3601);
    expect((changed.single['steps'] as List).single['done'], true);
    expect(original.single['title'], 'الأصل');
    expect(HomeJourney.validate(changed), isEmpty);
  });

  test('reject shrinking budget below existing steps', () {
    expect(
        () => HomeJourney.updateDetails(original, 'journey_1',
            title: 'قصير', budgetSeconds: 1799),
        throwsFormatException);
  });

  test('reject empty name, invalid duration and missing journey', () {
    expect(
        () => HomeJourney.updateDetails(original, 'journey_1',
            title: ' ', budgetSeconds: 3600),
        throwsFormatException);
    expect(
        () => HomeJourney.updateDetails(original, 'journey_1',
            title: 'صحيح', budgetSeconds: 28801),
        throwsFormatException);
    expect(
        () => HomeJourney.updateDetails(original, 'missing',
            title: 'صحيح', budgetSeconds: 3600),
        throwsFormatException);
  });
}
