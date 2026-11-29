import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/assessment_engine.dart';

void main() {
  test('score and missed questions preserve source metadata', () {
    final result = AssessmentEngine.result(questions: [
      {
        'field0': 'س1',
        'field1': 'ج1',
        'field2': 'رياضيات',
        'sourceId': 'lecture1',
        'startMs': 1200
      },
      {'field0': 'س2', 'field1': 'ج2', 'field2': 'علوم'},
    ], recalled: [
      false,
      true
    ], completedAt: DateTime.utc(2026, 1, 1));
    expect(result['percent'], 50);
    expect((result['missed'] as List).single['sourceId'], 'lecture1');
    expect(AssessmentEngine.reviewSubjects(result), ['رياضيات']);
  });
  test('empty test is rejected', () {
    expect(
        () => AssessmentEngine.result(
            questions: [], recalled: [], completedAt: DateTime.now()),
        throwsArgumentError);
  });
}
