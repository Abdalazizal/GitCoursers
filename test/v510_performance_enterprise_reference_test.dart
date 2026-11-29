import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_reference_benchmark.dart';
import 'package:smart_horizons_academy/core/learning/performance_error_diagnostics.dart';

void main() {
  test('deterministic benchmark for 0, 1000 and 5000 records', () {
    final start = DateTime(2025, 1, 1);
    for (final size in [0, 1000, 5000]) {
      final result =
          PerformanceReferenceBenchmark.run(count: size, start: start);
      expect(result['consistent'], true);
      expect(result['observedCorrect'], (size + 1) ~/ 2);
    }
  });
  test('repeated errors require verified bank linkage', () {
    final start = DateTime(2025, 1, 1);
    final attempts = [
      for (var i = 0; i < 3; i++)
        <String, dynamic>{
          'id': 'a$i',
          'grading': 'objective_auto',
          'completedAt': start.add(Duration(minutes: i)).toIso8601String(),
          'questionEvidence': [
            {'questionId': 'q', 'skillId': 's', 'correct': false}
          ],
        },
    ];
    final integrity = <String, dynamic>{
      'rows': [
        for (var i = 0; i < 3; i++)
          {'attemptId': 'a$i', 'questionId': 'q', 'status': 'linked'},
      ]
    };
    final result = PerformanceErrorDiagnostics.analyze(
        attempts: attempts,
        integrity: integrity,
        start: start,
        end: start.add(const Duration(hours: 1)));
    expect(result['verifiedAnswers'], 3);
    expect((result['repeatedErrors'] as List).length, 1);
    integrity['rows'] = [
      {'attemptId': 'a0', 'questionId': 'q', 'status': 'missing_question'}
    ];
    final unverified = PerformanceErrorDiagnostics.analyze(
        attempts: attempts,
        integrity: integrity,
        start: start,
        end: start.add(const Duration(hours: 1)));
    expect((unverified['repeatedErrors'] as List), isEmpty);
  });
  test('invalid windows are rejected', () {
    final at = DateTime(2025);
    expect(
        () => PerformanceErrorDiagnostics.analyze(
            attempts: [], integrity: {}, start: at, end: at),
        throwsArgumentError);
    expect(() => PerformanceReferenceBenchmark.attempts(-1, at),
        throwsArgumentError);
  });
}
