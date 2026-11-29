import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/assessment_engine.dart';
import 'package:smart_horizons_academy/core/learning/lesson_review_recommendations.dart';

void main() {
  test('self assessment stores stable question IDs for missed questions', () {
    final result = AssessmentEngine.result(questions: [
      {'id': 'q1', 'field0': 'Q', 'field1': 'A', 'field2': 'Math'}
    ], recalled: [
      false
    ], completedAt: DateTime(2026));
    expect((result['missed'] as List).first['questionId'], 'q1');
  });

  test('recommendations require explicit links and ignore legacy missing IDs',
      () {
    final results = LessonReviewRecommendations.fromHistory(
      history: [
        {
          'grading': 'self_reported',
          'missed': [
            {'questionId': 'q1'},
            {'question': 'legacy'}
          ]
        },
        {
          'grading': 'self_reported',
          'missed': [
            {'questionId': 'q1'}
          ]
        },
        {
          'grading': 'automatic',
          'missed': [
            {'questionId': 'q2'}
          ]
        },
      ],
      links: [
        {
          'nodeId': 'lesson1',
          'collectionKey': 'stage3_questions',
          'recordId': 'q1'
        },
        {
          'nodeId': 'lesson2',
          'collectionKey': 'stage3_questions',
          'recordId': 'q2'
        },
      ],
      nodes: [
        {'id': 'lesson1', 'title': 'Algebra'},
        {'id': 'lesson2', 'title': 'Physics'}
      ],
    );
    expect(results.length, 1);
    expect(results.first['title'], 'Algebra');
    expect(results.first['missedCount'], 2);
  });
}
