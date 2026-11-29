import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_skill_guidance.dart';

void main() {
  Map<String, dynamic> evidence(List<Map<String, dynamic>> skills) =>
      {'skills': skills};
  Map<String, dynamic> skill(String id, int answers, int wrong) => {
        'skillId': id,
        'answers': answers,
        'correct': answers - wrong,
        'incorrect': wrong,
        'accuracy': 100 * (answers - wrong) / answers,
        'enoughEvidence': answers >= 4,
      };
  test('Exact competence IDs link and generate evidence-based review', () {
    final result = PerformanceSkillGuidance.analyze(
      evidence: evidence([skill('s1', 5, 4)]),
      nodes: [
        {
          'id': 's1',
          'title': 'تحليل البيانات',
          'level': 8,
          'prerequisites': ['s0']
        },
        {'id': 's0', 'title': 'مقدمة', 'level': 7}
      ],
    );
    expect(result['linked'], 1);
    expect(result['review'], 1);
    expect((result['skills'] as List).single['prerequisites'], ['s0']);
  });
  test('Unknown ID is never linked by matching a title', () {
    final result = PerformanceSkillGuidance.analyze(
      evidence: evidence([skill('missing', 5, 5)]),
      nodes: [
        {'id': 'another', 'title': 'missing', 'level': 8}
      ],
    );
    expect(result['unlinked'], 1);
    expect(result['review'], 0);
  });
  test('Duplicate node IDs are ambiguous, not trusted', () {
    final result = PerformanceSkillGuidance.analyze(
      evidence: evidence([skill('s1', 4, 4)]),
      nodes: [
        {'id': 's1', 'level': 8},
        {'id': 's1', 'level': 8}
      ],
    );
    expect(result['ambiguous'], 1);
    expect(result['linked'], 0);
  });
  test('Sparse samples do not trigger confident review', () {
    final result = PerformanceSkillGuidance.analyze(
      evidence: evidence([skill('s1', 2, 2)]),
      nodes: [
        {'id': 's1', 'level': 8}
      ],
    );
    expect(result['review'], 0);
  });
  test('Missing prerequisite is counted and never invented', () {
    final result = PerformanceSkillGuidance.analyze(
      evidence: evidence([skill('s1', 4, 3)]),
      nodes: [
        {
          'id': 's1',
          'level': 8,
          'prerequisites': ['absent']
        }
      ],
    );
    expect(result['unresolvedPrerequisites'], 1);
    expect((result['skills'] as List).single['prerequisites'], isEmpty);
  });
  test('CSV guards formula-like identifiers', () {
    final result = PerformanceSkillGuidance.analyze(
        evidence: evidence([skill('=CMD', 4, 3)]), nodes: []);
    final csv = PerformanceSkillGuidance.csv(result);
    expect(csv, contains("'=CMD"));
    expect(csv, contains('skill_id'));
  });
}
