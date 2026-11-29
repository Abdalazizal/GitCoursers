import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_intelligence.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_weights.dart';

void main() {
  final now = DateTime.utc(2026, 11, 16, 12);

  test('missing or invalid weights fall back to 100 for every group', () {
    expect(HomeRecommendationWeights.normalize(null),
        {'task': 100, 'review': 100, 'progress': 100, 'assessment': 100});
    expect(
        HomeRecommendationWeights.normalize(
            {'task': 35, 'review': 'x', 'other': 120, 'progress': 150}),
        {'task': 100, 'review': 100, 'progress': 150, 'assessment': 100});
  });

  test(
      'a higher weight raises a group, and the default leaves scores unchanged',
      () {
    final plan = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'مهمة اليوم',
        'date': '2026-11-16',
        'minutes': 25,
        'done': false
      },
    ];
    final nodes = <Map<String, dynamic>>[];
    final subjects = <Map<String, dynamic>>[
      {'subject': 'فيزياء', 'percent': 40}
    ];
    final base = HomeIntelligence.rank(
        tasks: plan,
        nodes: nodes,
        progress: const [],
        subjects: subjects,
        now: now);
    final same = HomeIntelligence.rank(
        tasks: plan,
        nodes: nodes,
        progress: const [],
        subjects: subjects,
        now: now,
        weights: HomeRecommendationWeights.normalize(null));
    expect(same.map((r) => r['score']), base.map((r) => r['score']));
    final boosted = HomeIntelligence.rank(
        tasks: plan,
        nodes: nodes,
        progress: const [],
        subjects: subjects,
        now: now,
        weights: HomeRecommendationWeights.normalize({'assessment': 150}));
    final before =
        base.firstWhere((r) => r['type'] == 'assessment')['score'] as int;
    final after =
        boosted.firstWhere((r) => r['type'] == 'assessment')['score'] as int;
    expect(after, (before * 1.5).round());
    expect(boosted.firstWhere((r) => r['type'] == 'task')['score'],
        base.firstWhere((r) => r['type'] == 'task')['score']);
  });
}
