import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/core/learning/progress_integrity_audit.dart';
import 'package:smart_horizons_academy/core/learning/progress_enterprise_analytics.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'track', 'level': 2, 'title': 'مسار'},
    {'id': 'lesson', 'level': 5, 'title': 'درس', 'parentId': 'track'},
  ];
  test('Audit reports orphan, duplicate and inconsistent status', () {
    final rows = <Map<String, dynamic>>[
      {'id': 'lesson', 'status': 1},
      {'id': 'lesson', 'status': 2},
      {'id': 'unknown', 'status': 9},
    ];
    final result = ProgressIntegrityAudit.inspect(nodes: nodes, progress: rows);
    expect(result['duplicateProgress'], 1);
    expect(result['orphanProgress'], 1);
    expect(result['invalidStatus'], 1);
    expect(result['affectedCount'], 2);
  });
  test('Audit detects event continuity and never invents history', () {
    final rows = <Map<String, dynamic>>[
      {
        'id': 'lesson',
        'status': 2,
        'transitions': [
          {'from': 0, 'to': 1, 'at': '2026-01-01T00:00:00Z'},
          {'from': 0, 'to': 2, 'at': '2026-01-02T00:00:00Z'},
        ]
      }
    ];
    final result = ProgressIntegrityAudit.inspect(nodes: nodes, progress: rows);
    expect(result['brokenChain'], 1);
    expect((rows.single['transitions'] as List).length, 2);
  });
  test('Transition validation rejects chain discontinuity', () {
    final rows =
        LessonProgress.update([], 'lesson', 1, now: DateTime.utc(2026, 1, 1));
    (rows.single['transitions'] as List)
        .add({'from': 0, 'to': 2, 'at': '2026-01-02T00:00:00Z'});
    rows.single['status'] = 2;
    expect(LessonProgress.validate(rows), isNotEmpty);
  });
  test('Plan/lesson disagreement is disclosed as quality signal', () {
    final report = ProgressEnterpriseAnalytics.analyze(
        nodes: nodes,
        progress: [],
        plan: [
          {'id': 'p', 'nodeId': 'lesson', 'date': '2026-11-01', 'done': true}
        ],
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 2));
    expect(report['quality']['inconsistentPlanCompletion'], 1);
  });
  test('Large dataset audit counts without expanding history', () {
    final manyNodes =
        List.generate(10000, (i) => <String, dynamic>{'id': 'l$i', 'level': 5});
    final manyProgress = List.generate(
        10000, (i) => <String, dynamic>{'id': 'l$i', 'status': 2});
    final result = ProgressIntegrityAudit.inspect(
        nodes: manyNodes, progress: manyProgress);
    expect(result['affectedCount'], 0);
    expect(result['totalProgress'], 10000);
  });
}
