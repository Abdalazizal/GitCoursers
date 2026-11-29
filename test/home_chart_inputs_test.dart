import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_view.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_actions.dart';

void main() {
  // Noon UTC keeps the local calendar day the same in every time zone used by the app.
  final now = DateTime.utc(2026, 11, 16, 12);

  test('focus minutes count only valid sessions that ended today', () {
    final focus = <Map<String, dynamic>>[
      {
        'title': 'a',
        'seconds': 1800,
        'endedAt': DateTime.utc(2026, 11, 16, 12).toIso8601String()
      },
      {
        'title': 'b',
        'seconds': 600,
        'endedAt': DateTime.utc(2026, 11, 16, 12).toIso8601String()
      },
      {
        'title': 'old',
        'seconds': 3600,
        'endedAt': DateTime.utc(2026, 11, 15, 12).toIso8601String()
      },
      {
        'title': 'negative',
        'seconds': -5,
        'endedAt': DateTime.utc(2026, 11, 16, 12).toIso8601String()
      },
      {'title': 'no end', 'seconds': 100},
    ];
    expect(HomeActivityView.focusMinutesOn(focus, now), 40);
    expect(HomeActivityView.focusMinutesOn(const [], now), 0);
  });

  test('accepted suggestions are filtered by their planned day and period', () {
    final plan = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'a',
        'date': '2026-11-16',
        'minutes': 25,
        'done': false,
        'source': 'home_recommendation'
      },
      {
        'id': 'b',
        'nodeId': 'l2',
        'title': 'b',
        'date': '2026-11-10',
        'minutes': 25,
        'done': false,
        'source': 'home_recommendation'
      },
      {
        'id': 'c',
        'nodeId': 'l3',
        'title': 'c',
        'date': '2026-10-01',
        'minutes': 25,
        'done': false,
        'source': 'home_recommendation'
      },
      {
        'id': 'm',
        'nodeId': 'manual:m',
        'title': 'm',
        'date': '2026-11-16',
        'minutes': 25,
        'done': false,
        'source': 'manual'
      },
    ];
    List<Object?> ids(String period) => [
          for (final r
              in HomeRecommendationActions.acceptedInPeriod(plan, period, now))
            r['id']
        ];
    expect(ids('all'), ['a', 'b', 'c']);
    expect(ids('today'), ['a']);
    expect(ids('week'), ['a', 'b']);
    expect(ids('month'), ['a', 'b']);
    expect(() => HomeRecommendationActions.acceptedInPeriod(plan, 'year', now),
        throwsArgumentError);
  });

  test('the search and lesson shortcuts are offered by the home module', () {
    expect(HomeHub.shortcutIds.contains('search'), isTrue);
    expect(HomeHub.shortcutIds.contains('open_lesson'), isTrue);
  });
}
