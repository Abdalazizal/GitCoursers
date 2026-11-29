import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_goals.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';

void main() {
  final today = DateTime(2026, 11, 18, 10);
  test('edit goal retains identity and archive state', () {
    final goals = HomeGoals.archive(
        HomeGoals.add([],
            id: 'g1',
            title: 'قديم',
            metric: 'tasks',
            target: 3,
            start: today,
            due: today),
        'g1',
        true);
    final edited = HomeGoals.update(goals, 'g1',
        title: 'جديد',
        metric: 'lessons',
        target: 8,
        start: today,
        due: today.add(const Duration(days: 7)));
    expect(edited.single['id'], 'g1');
    expect(edited.single['archived'], true);
    expect(edited.single['target'], 8);
    expect(goals.single['title'], 'قديم');
    expect(HomeGoals.validate(edited), isEmpty);
  });
  test('deletion only removes requested goal', () {
    var goals = HomeGoals.add([],
        id: 'a',
        title: 'أ',
        metric: 'tasks',
        target: 1,
        start: today,
        due: today);
    goals = HomeGoals.add(goals,
        id: 'b',
        title: 'ب',
        metric: 'tasks',
        target: 2,
        start: today,
        due: today);
    expect(HomeGoals.delete(goals, 'a').single['id'], 'b');
    expect(goals.length, 2);
    expect(() => HomeGoals.delete(goals, 'missing'), throwsFormatException);
  });
  test(
      'journey deletion is immutable, preserves other journeys and supports empty result',
      () {
    final ranked = <Map<String, dynamic>>[
      {
        'id': 't1',
        'title': 'مهمة',
        'type': 'task',
        'reason': 'أولوية',
        'durationSeconds': 1200,
        'minutes': 20,
      }
    ];
    final first = HomeJourney.draft(ranked, minutes: 20, now: today);
    final second = HomeJourney.draft(ranked,
        minutes: 20, now: today.add(const Duration(seconds: 1)));
    final original = [first, second];
    final remaining = HomeJourney.delete(original, first['id'].toString());
    expect(remaining.single['id'], second['id']);
    expect(original.length, 2);
    expect(HomeJourney.validate(remaining), isEmpty);
    expect(HomeJourney.delete(remaining, second['id'].toString()), isEmpty);
    expect(
        () => HomeJourney.delete(original, 'missing'), throwsFormatException);
  });
  test('journey supports seconds without rounding budget', () {
    final ranked = <Map<String, dynamic>>[
      {
        'id': 't1',
        'title': 'مهمة',
        'type': 'task',
        'reason': 'أولوية',
        'durationSeconds': 12000,
        'minutes': 200,
      }
    ];
    final journey = HomeJourney.draft(ranked,
        minutes: 6, availableSeconds: 301, now: today);
    expect(journey['durationSeconds'], 301);
    expect(journey['minutes'], 6);
    expect((journey['steps'] as List).first['durationSeconds'], 301);
    expect(HomeJourney.validate([journey]), isEmpty);
    expect(
        () => HomeJourney.draft(ranked,
            minutes: 1, availableSeconds: 299, now: today),
        throwsFormatException);
  });
}
