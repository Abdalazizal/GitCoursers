import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_enterprise_report.dart';
import 'package:smart_horizons_academy/core/learning/performance_skill_trends.dart';

void main() {
  final start = DateTime(2026, 1, 1);
  final end = DateTime(2026, 1, 2);
  test('reference evidence: 1 correct and 1 incorrect, rate 50%', () {
    final attempts = [
      for (final correct in [true, false])
        {
          'id': 'a$correct',
          'grading': 'objective_auto',
          'completedAt': start.toIso8601String(),
          'questionEvidence': [
            {'questionId': 'q1', 'skillId': 's1', 'correct': correct}
          ],
        }
    ];
    final trend = PerformanceSkillTrends.buckets(
        attempts: attempts, start: start, end: end, count: 4);
    final report = PerformanceEnterpriseReport.assemble(
        start: start,
        end: end,
        integrity: {'checked': 2, 'linked': 1, 'missingQuestion': 1},
        skills: {
          'skills': [
            {'skillId': 's1'}
          ]
        },
        guidance: {'linked': 1, 'unlinked': 0},
        trend: trend,
        filters: {'subject': 'all'});
    expect(report['trendAnswers'], 2);
    expect(report['trendAccuracy'], 50.0);
    expect(report['linkageRate'], 50.0);
    expect(report['consistentTrendTotals'], true);
    expect((report['issues'] as Map)['missingQuestion'], 1);
    expect((trend[0]['events'] as List).length, 2);
  });
  test('empty evidence is unknown, not zero accuracy', () {
    final trend =
        PerformanceSkillTrends.buckets(attempts: [], start: start, end: end);
    final report = PerformanceEnterpriseReport.assemble(
        start: start,
        end: end,
        integrity: {'checked': 0, 'linked': 0},
        skills: {'skills': []},
        guidance: {},
        trend: trend,
        filters: {});
    expect(report['trendAccuracy'], isNull);
    expect(report['linkageRate'], isNull);
  });
  test('CSV neutralizes formulas and preserves audit metadata', () {
    final report = PerformanceEnterpriseReport.assemble(
        start: start,
        end: end,
        integrity: {'checked': 0, 'linked': 0},
        skills: {'skills': []},
        guidance: {},
        trend: PerformanceSkillTrends.buckets(
            attempts: [], start: start, end: end),
        filters: {'subject': '=HYPERLINK(1)'});
    final csv = PerformanceEnterpriseReport.csv(report);
    expect(csv, startsWith('\uFEFF'));
    expect(csv, contains("'=HYPERLINK(1)"));
    expect(csv, contains('schemaVersion'));
  });
  test('invalid window rejected', () {
    expect(
        () => PerformanceEnterpriseReport.assemble(
            start: end,
            end: start,
            integrity: {},
            skills: {},
            guidance: {},
            trend: [],
            filters: {}),
        throwsArgumentError);
  });
}
