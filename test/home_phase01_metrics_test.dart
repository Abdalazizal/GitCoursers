import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_metric_evidence.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';

void main() {
  test('provenance is explicit; completion is not objective mastery', () {
    final evidence = HomeMetricEvidence.fromRecords(nodes: [
      {'id': 'l1', 'title': 'درس'},
      {'id': 'l2'}
    ], progress: [
      {'id': 'l1', 'status': 2},
      {'id': 'ghost', 'status': 2}
    ], tasks: [
      {'id': 't1', 'date': '2026-11-11', 'done': true},
      {'id': 't2', 'date': '2026-11-12', 'done': false},
    ], assessments: [
      {'id': 'a1', 'percent': 45}
    ], focusHistory: const [], now: DateTime(2026, 11, 14));
    final byId = {for (final item in evidence) item.id: item};
    expect(byId['lessons']!.display, '1 / 2');
    expect(byId['lessons']!.percentage, 50);
    expect(byId['tasks']!.percentage, 50);
    expect(byId['overdue']!.value, 1);
    expect(byId['self_assessments']!.display, '1');
    expect(byId['self_assessments']!.description, contains('ذاتي'));
    expect(byId['tasks']!.sourceKey, StudyPlan.key);
  });

  test('a corrupt source is never displayed as trustworthy zero', () {
    final metrics = HomeMetricEvidence.fromRecords(
        nodes: const [],
        progress: const [],
        tasks: const [],
        assessments: const [],
        focusHistory: const [],
        unreadable: {StudyPlan.key},
        now: DateTime(2026, 11, 14));
    expect(
        metrics
            .where((m) => m.sourceKey == StudyPlan.key)
            .every((m) => m.unavailable && m.display == 'غير متاح'),
        isTrue);
    expect(metrics.first.percentage, isNull);
  });
}
