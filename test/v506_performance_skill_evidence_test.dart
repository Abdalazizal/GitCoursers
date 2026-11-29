import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_skill_evidence.dart';

void main() {
  final start = DateTime(2026, 1, 1);
  final end = DateTime(2026, 1, 3);
  Map<String, dynamic> attempt(
          int id, DateTime at, List<Map<String, dynamic>> evidence) =>
      {
        'id': 'attempt_$id',
        'grading': 'objective_auto',
        'completedAt': at.toIso8601String(),
        'trackId': 't1',
        'questionEvidence': evidence,
      };
  test('Repeated errors are evidenced by two separate attempts', () {
    final a = attempt(1, start, [
      {'questionId': 'q1', 'skillId': 's1', 'correct': false}
    ]);
    final b = attempt(2, end, [
      {'questionId': 'q1', 'skillId': 's1', 'correct': false}
    ]);
    final result = PerformanceSkillEvidence.analyze(
        attempts: [a, b], start: start, end: end);
    expect(result['questions'], 2);
    expect((result['repeatedErrors'] as List).single['incorrect'], 2);
    expect((result['skills'] as List).single['accuracy'], 0.0);
  });
  test('Unlinked and invalid evidence are not fabricated into skills', () {
    final a = attempt(1, start, [
      {'questionId': 'q1', 'correct': true},
      {'questionId': 'q2', 'skillId': 's2', 'correct': 'yes'}
    ]);
    final result =
        PerformanceSkillEvidence.analyze(attempts: [a], start: start, end: end);
    expect(result['missingSkill'], 1);
    expect(result['invalidEvidence'], 1);
    expect(result['skills'], isEmpty);
  });
  test('Duplicate attempt ids and out of range timestamps are excluded', () {
    final a = attempt(1, start, [
      {'questionId': 'q1', 'skillId': 's1', 'correct': true}
    ]);
    final b = attempt(1, end, [
      {'questionId': 'q1', 'skillId': 's1', 'correct': false}
    ]);
    final c = attempt(3, end.add(const Duration(minutes: 1)), [
      {'questionId': 'q1', 'skillId': 's1', 'correct': false}
    ]);
    final result = PerformanceSkillEvidence.analyze(
        attempts: [a, b, c], start: start, end: end);
    expect(result['attempts'], 1);
    expect(result['invalidEvidence'], 1);
    expect(result['questions'], 1);
  });
  test('Subject restriction does not guess question subject', () {
    final a = attempt(1, start, [
      {'questionId': 'q1', 'skillId': 's1', 'correct': false}
    ]);
    final result = PerformanceSkillEvidence.analyze(
        attempts: [a], start: start, end: end, subject: 'Math');
    expect(result['subjectLimited'], true);
    expect(result['skills'], isEmpty);
  });
  test('CSV includes sources and formula safety', () {
    final a = attempt(1, start, [
      {'questionId': '=bad', 'skillId': 's1', 'correct': false}
    ]);
    final result =
        PerformanceSkillEvidence.analyze(attempts: [a], start: start, end: end);
    final csv = PerformanceSkillEvidence.csv(result, start, end);
    expect(csv, contains('s1'));
    expect(csv, contains('start'));
  });
}
