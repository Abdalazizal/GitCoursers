import 'dart:math' as math;
import 'performance_skill_trends.dart';
import 'performance_skill_evidence.dart';

/// Deterministic synthetic fixture generator and computation benchmark.
/// No UI frame-time or device-performance claims are made here.
class PerformanceReferenceBenchmark {
  static List<Map<String, dynamic>> attempts(int count, DateTime start) {
    if (count < 0 || count > 100000) {
      throw ArgumentError('Invalid fixture size');
    }
    return List.generate(
        count,
        (i) => <String, dynamic>{
              'id': 'fixture-$i',
              'grading': 'objective_auto',
              'trackId': 'fixture',
              'completedAt': start.add(Duration(seconds: i)).toIso8601String(),
              'questionEvidence': [
                {
                  'questionId': 'q-${i % 10}',
                  'skillId': 'skill-${i % 5}',
                  'correct': i.isEven
                },
              ],
            });
  }

  static Map<String, dynamic> run(
      {required int count, required DateTime start}) {
    final end = start.add(Duration(seconds: math.max(count, 1)));
    final input = attempts(count, start);
    final clock = Stopwatch()..start();
    final skills = PerformanceSkillEvidence.analyze(
        attempts: input, start: start, end: end, track: 'fixture');
    final buckets = PerformanceSkillTrends.buckets(
        attempts: input, start: start, end: end, track: 'fixture', count: 24);
    clock.stop();
    final answers = buckets.fold<int>(0, (s, b) => s + (b['answers'] as int));
    return <String, dynamic>{
      'fixtureCount': count,
      'elapsedMicroseconds': clock.elapsedMicroseconds,
      'analyzedAnswers': skills['questions'],
      'bucketAnswers': answers,
      'expectedCorrect': (count + 1) ~/ 2,
      'observedCorrect':
          buckets.fold<int>(0, (s, b) => s + (b['correct'] as int)),
      'consistent': answers == count && skills['questions'] == count,
      'note': 'Synthetic engine timing only; not a measured UI frame rate.',
    };
  }
}
