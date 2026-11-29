import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'ta', 'title': 'المسار أ', 'level': 2, 'parentId': ''},
    {'id': 'ma', 'title': 'الرياضيات', 'level': 1, 'parentId': 'ta'},
    {'id': 'n1', 'title': 'درس 1', 'level': 5, 'parentId': 'ma'},
    {'id': 'n2', 'title': 'درس 2', 'level': 5, 'parentId': 'ma'},
    {'id': 'n3', 'title': 'درس 3', 'level': 5, 'parentId': 'ma'},
    {'id': 'tb', 'title': 'المسار ب', 'level': 2, 'parentId': ''},
    {'id': 'n4', 'title': 'درس 4', 'level': 5, 'parentId': 'tb'},
    {'id': 'loose', 'title': 'درس بلا مسار', 'level': 5, 'parentId': ''},
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'n1', 'status': 2, 'completedAt': '2026-11-12T08:00:00'},
    {'id': 'n2', 'status': 1, 'updatedAt': '2026-11-13T08:00:00'},
    {'id': 'n4', 'status': 2, 'completedAt': '2026-11-14T08:00:00'},
    {'id': 'loose', 'status': 1, 'updatedAt': '2026-11-14T09:00:00'},
  ];

  test(
      'track summary counts lessons under the track and shows the last lesson in progress',
      () {
    final rows = ProgressTracking.summaries(nodes, progress);
    final a = rows.firstWhere((r) => r['track'] == 'المسار أ');
    expect(a['total'], 3);
    expect(a['done'], 1);
    expect(a['percent'], 33);
    expect(a['lastInProgress'], 'درس 2');
    final b = rows.firstWhere((r) => r['track'] == 'المسار ب');
    expect(b['percent'], 100);
    expect(b['lastInProgress'], isNull);
  });

  test(
      'evidence lists completed lessons newest first, and unassigned counts lessons without a track',
      () {
    final evidence = ProgressTracking.evidence(nodes, progress);
    expect(evidence.map((e) => e['title']).toList(), ['درس 4', 'درس 1']);
    expect(evidence.first['track'], 'المسار ب');
    expect(ProgressTracking.unassigned(nodes, progress), 1);
  });

  test(
      'a lesson with an unmet prerequisite is locked, and a completed prerequisite unlocks it',
      () {
    final gated = <Map<String, dynamic>>[
      {'id': 'p1', 'title': 'أساس', 'level': 5, 'parentId': ''},
      {
        'id': 'p2',
        'title': 'تالٍ',
        'level': 5,
        'parentId': '',
        'prerequisites': ['p1']
      },
      {
        'id': 'p3',
        'title': 'متقدم',
        'level': 5,
        'parentId': '',
        'prerequisites': ['p1', 'p2']
      },
      {
        'id': 'p4',
        'title': 'بمتطلب مفقود',
        'level': 5,
        'parentId': '',
        'prerequisites': ['ghost']
      },
    ];
    final before = ProgressTracking.locked(gated, const []);
    expect(before.map((r) => r['title']).toList(),
        ['تالٍ', 'متقدم', 'بمتطلب مفقود']);
    expect(before[0]['requires'], 'أساس');
    expect(before[1]['requires'], 'أساس، تالٍ');
    expect(before.last['requires'], 'متطلب غير موجود (ghost)');

    final after = ProgressTracking.locked(gated, [
      {'id': 'p1', 'status': 2, 'completedAt': '2026-11-10T08:00:00'},
    ]);
    expect(after.map((r) => r['title']).toList(), ['متقدم', 'بمتطلب مفقود']);
  });
}
