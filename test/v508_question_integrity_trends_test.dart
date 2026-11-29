import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_question_integrity.dart';
import 'package:smart_horizons_academy/core/learning/performance_skill_trends.dart';

void main() {
  final start = DateTime(2026, 1, 1);
  final end = DateTime(2026, 1, 2);
  Map<String, dynamic> attempt(String id, DateTime at, String question,
          String skill, bool correct) =>
      {
        'id': id,
        'grading': 'objective_auto',
        'completedAt': at.toIso8601String(),
        'questionEvidence': [
          {'questionId': question, 'skillId': skill, 'correct': correct}
        ],
      };
  test('known reference: exact question and skill linkage', () {
    final result = PerformanceQuestionIntegrity.inspect(questions: [
      {'id': 'q1', 'skillId': 's1'}
    ], nodes: [
      {'id': 's1', 'level': 8}
    ], attempts: [
      attempt('a1', start, 'q1', 's1', false)
    ], start: start, end: end);
    expect(result['checked'], 1);
    expect(result['linked'], 1);
    expect(result['skillMismatch'], 0);
  });
  test('known reference: mismatch and absent question are distinct', () {
    final result = PerformanceQuestionIntegrity.inspect(questions: [
      {'id': 'q1', 'skillId': 's1'}
    ], nodes: [
      {'id': 's1', 'level': 8},
      {'id': 's2', 'level': 8}
    ], attempts: [
      attempt('a1', start, 'q1', 's2', false),
      attempt('a2', end, 'q2', 's1', true)
    ], start: start, end: end);
    expect(result['skillMismatch'], 1);
    expect(result['missingQuestion'], 1);
  });
  test('known reference: duplicate question ID is never trusted', () {
    final result = PerformanceQuestionIntegrity.inspect(questions: [
      {'id': 'q1', 'skillId': 's1'},
      {'id': 'q1', 'skillId': 's1'}
    ], nodes: [
      {'id': 's1', 'level': 8}
    ], attempts: [
      attempt('a', start, 'q1', 's1', true)
    ], start: start, end: end);
    expect(result['duplicateQuestion'], 1);
    expect(result['linked'], 0);
  });
  test('known reference: boundary buckets and accuracy', () {
    final rows = PerformanceSkillTrends.buckets(attempts: [
      attempt('a', start, 'q1', 's1', false),
      attempt('b', end, 'q1', 's1', true)
    ], start: start, end: end, count: 2, skillId: 's1');
    expect(rows[0]['answers'], 1);
    expect(rows[0]['accuracy'], 0.0);
    expect(rows[1]['answers'], 1);
    expect(rows[1]['accuracy'], 100.0);
  });
  test('empty time bucket has null accuracy, not zero', () {
    final rows =
        PerformanceSkillTrends.buckets(attempts: [], start: start, end: end);
    expect(rows.every((r) => r['accuracy'] == null), isTrue);
  });
  test('duplicate attempts are not double counted', () {
    final a = attempt('same', start, 'q1', 's1', true);
    final rows = PerformanceSkillTrends.buckets(
        attempts: [a, a], start: start, end: end);
    expect(rows.fold<int>(0, (sum, r) => sum + (r['answers'] as int)), 1);
  });
  test('CSV neutralizes spreadsheet formula cells', () {
    final result = PerformanceQuestionIntegrity.inspect(
        questions: [],
        nodes: [],
        attempts: [attempt('a', start, '=1+1', 's1', true)],
        start: start,
        end: end);
    expect(PerformanceQuestionIntegrity.csv(result, start, end),
        contains("'=1+1"));
  });
}
