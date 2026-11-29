import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';

void main() {
  final now = DateTime.utc(2026, 11, 18);
  Map<String, dynamic> journey() => <String, dynamic>{
        'id': 'j-1',
        'title': 'رحلة دراسية',
        'date': '2026-11-18',
        'createdAt': now.toIso8601String(),
        'minutes': 30,
        'durationSeconds': 1800,
        'steps': <Map<String, dynamic>>[
          {
            'id': 's-1',
            'title': 'درس',
            'type': 'lesson',
            'sourceId': 'l-1',
            'minutes': 10,
            'durationSeconds': 600,
            'done': false
          },
        ],
      };

  test('rejects malformed optional links before creating a journey', () {
    expect(() => HomeJourney.draft([], minutes: 30, now: now, goalId: '  '),
        throwsFormatException);
    expect(
        () => HomeJourney.draft([],
            minutes: 30, now: now, curriculumNodeId: ' bad-id '),
        throwsFormatException);
  });

  test('malformed persisted steps fail safely before completion update', () {
    final damaged = {
      ...journey(),
      'steps': <dynamic>['not-a-step']
    };
    expect(HomeJourney.validate([damaged]), isNotEmpty);
    expect(() => HomeJourney.setStep([damaged], 'j-1', 's-1', true, now),
        throwsFormatException);
  });

  test('malformed persisted steps fail safely before budget edit', () {
    final damaged = {
      ...journey(),
      'steps': <dynamic>[null]
    };
    expect(
        () => HomeJourney.updateDetails([damaged], 'j-1',
            title: 'عنوان جديد', budgetSeconds: 1900),
        throwsFormatException);
  });

  test('valid journey preserves original data after updating a step', () {
    final source = [journey()];
    final updated = HomeJourney.setStep(source, 'j-1', 's-1', true, now);
    expect((source.single['steps'] as List).single['done'], false);
    expect((updated.single['steps'] as List).single['done'], true);
    expect(HomeJourney.validate(updated), isEmpty);
  });
}
