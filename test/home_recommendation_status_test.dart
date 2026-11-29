import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_actions.dart';

void main() {
  final now = DateTime.utc(2026, 11, 16, 12);
  final plan = <Map<String, dynamic>>[
    {
      'id': 'a',
      'source': 'home_recommendation',
      'date': '2026-11-16',
      'done': true
    },
    {
      'id': 'b',
      'source': 'home_recommendation',
      'date': '2026-11-16',
      'done': false
    },
    {'id': 'c', 'source': 'manual', 'date': '2026-11-16', 'done': true},
  ];

  test('status all keeps every accepted suggestion and ignores manual tasks',
      () {
    final ids = [
      for (final r
          in HomeRecommendationActions.acceptedInPeriod(plan, 'all', now))
        r['id']
    ];
    expect(ids, ['a', 'b']);
  });

  test('status completed keeps only done accepted suggestions', () {
    final ids = [
      for (final r in HomeRecommendationActions.acceptedInPeriod(
          plan, 'all', now,
          status: 'completed'))
        r['id']
    ];
    expect(ids, ['a']);
  });

  test('status open keeps only unfinished accepted suggestions', () {
    final ids = [
      for (final r in HomeRecommendationActions.acceptedInPeriod(
          plan, 'all', now,
          status: 'open'))
        r['id']
    ];
    expect(ids, ['b']);
  });

  test('unknown status is refused', () {
    expect(
        () => HomeRecommendationActions.acceptedInPeriod(plan, 'all', now,
            status: 'late'),
        throwsArgumentError);
  });
}
