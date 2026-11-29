import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_actions.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'phys', 'level': 1, 'title': 'فيزياء', 'parentId': null},
    {'id': 'chem', 'level': 1, 'title': 'كيمياء', 'parentId': null},
    {'id': 'l1', 'level': 5, 'title': 'الحركة', 'parentId': 'phys'},
    {'id': 'l2', 'level': 5, 'title': 'الروابط', 'parentId': 'chem'},
  ];
  final plan = <Map<String, dynamic>>[
    {
      'id': 'a',
      'nodeId': 'l1',
      'title': 'مهمة',
      'date': '2026-11-14',
      'minutes': 25,
      'done': false
    },
  ];
  final rows = <Map<String, dynamic>>[
    {'type': 'task', 'id': 'a', 'title': 'مهمة', 'score': 110},
    {'type': 'lesson', 'id': 'l2', 'title': 'الروابط', 'score': 75},
    {'type': 'lesson', 'id': 'l1', 'title': 'الحركة', 'score': 75},
    {
      'type': 'assessment',
      'id': 'فيزياء',
      'title': 'مراجعة فيزياء',
      'score': 40
    },
  ];

  test(
      'subject is read from the lesson, the task lesson, or the assessment subject',
      () {
    expect(
        HomeRecommendationActions.subjectOf(rows[0], plan: plan, nodes: nodes),
        'فيزياء');
    expect(
        HomeRecommendationActions.subjectOf(rows[1], plan: plan, nodes: nodes),
        'كيمياء');
    expect(
        HomeRecommendationActions.subjectOf(rows[3], plan: plan, nodes: nodes),
        'فيزياء');
  });

  test('type, subject and priority filters combine', () {
    expect(
        HomeRecommendationActions.filter(rows,
                type: 'lesson', plan: plan, nodes: nodes)
            .map((r) => r['id']),
        ['l2', 'l1']);
    expect(
        HomeRecommendationActions.filter(rows,
                subject: 'فيزياء', plan: plan, nodes: nodes)
            .map((r) => r['id']),
        ['a', 'l1', 'فيزياء']);
    expect(
        HomeRecommendationActions.filter(rows,
                priority: 'high', plan: plan, nodes: nodes)
            .map((r) => r['id']),
        ['a']);
    expect(
        HomeRecommendationActions.filter(rows,
                priority: 'medium', plan: plan, nodes: nodes)
            .length,
        2);
    expect(
        HomeRecommendationActions.filter(rows,
                priority: 'low', plan: plan, nodes: nodes)
            .single['id'],
        'فيزياء');
    expect(
        () => HomeRecommendationActions.filter(rows,
            priority: 'x', plan: plan, nodes: nodes),
        throwsArgumentError);
  });

  test('quality stats count accepted, completed and dismissed records', () {
    final journal = <Map<String, dynamic>>[
      {
        'id': 'r1',
        'nodeId': 'l1',
        'title': 'x',
        'date': '2026-11-16',
        'minutes': 25,
        'done': true,
        'source': 'home_recommendation'
      },
      {
        'id': 'r2',
        'nodeId': 'l2',
        'title': 'y',
        'date': '2026-11-16',
        'minutes': 25,
        'done': false,
        'source': 'home_recommendation'
      },
      {
        'id': 'm',
        'nodeId': 'l1',
        'title': 'z',
        'date': '2026-11-16',
        'minutes': 25,
        'done': true,
        'source': 'manual'
      },
    ];
    expect(
        HomeRecommendationActions.qualityStats(journal, [
          {'key': 'lesson:l2'}
        ]),
        {'accepted': 2, 'completed': 1, 'dismissed': 1});
    expect(HomeRecommendationActions.qualityStats(const [], null),
        {'accepted': 0, 'completed': 0, 'dismissed': 0});
  });
}
