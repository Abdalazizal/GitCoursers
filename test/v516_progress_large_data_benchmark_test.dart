import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/progress_enterprise_analytics.dart';
import 'package:smart_horizons_academy/core/learning/progress_integrity_audit.dart';

void main() {
  test('10k lessons: analyze and audit real generated reference data', () {
    final nodes = <Map<String, dynamic>>[
      {'id': 'track', 'level': 2, 'title': 'مسار'},
      {'id': 'course', 'level': 3, 'parentId': 'track', 'title': 'دورة'},
      {'id': 'unit', 'level': 4, 'parentId': 'course', 'title': 'وحدة'},
      for (var i = 0; i < 10000; i++)
        {'id': 'lesson_$i', 'level': 5, 'parentId': 'unit', 'title': 'درس $i'},
    ];
    final progress = <Map<String, dynamic>>[
      for (var i = 0; i < 10000; i++)
        {
          'id': 'lesson_$i',
          'status': i % 3,
          'updatedAt': '2026-11-19T00:00:00Z'
        },
    ];
    final clock = Stopwatch()..start();
    final analytics = ProgressEnterpriseAnalytics.analyze(
        nodes: nodes,
        progress: progress,
        plan: [],
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 30));
    final analyzeMs = clock.elapsedMilliseconds;
    clock.reset();
    final audit =
        ProgressIntegrityAudit.inspect(nodes: nodes, progress: progress);
    final auditMs = clock.elapsedMilliseconds;
    // Real measured timings are printed by the test runner, not guessed.
    // ignore: avoid_print
    print('V5.16 10000 lessons: analyze=${analyzeMs}ms audit=${auditMs}ms');
    expect((analytics['groups'] as List), isNotEmpty);
    expect(audit, isNotNull);
  });
}
