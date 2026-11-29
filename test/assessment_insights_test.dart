import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/assessment_insights.dart';

void main() {
  test('aggregates self-assessment by subject and sorts weakest first', () {
    final result = AssessmentInsights.bySubject([
      {
        'bySubject': {
          'رياضيات': {'total': 4, 'correct': 2},
          'علوم': {'total': 2, 'correct': 2}
        }
      },
      {
        'bySubject': {
          'رياضيات': {'total': 2, 'correct': 1}
        }
      },
    ]);
    expect(result.length, 2);
    expect(result.first['subject'], 'رياضيات');
    expect(result.first['questions'], 6);
    expect(result.first['recalled'], 3);
    expect(result.first['percent'], 50);
    expect(result.first['attempts'], 2);
  });
  test('skips corrupt or impossible values', () {
    expect(
        AssessmentInsights.bySubject([
          {
            'bySubject': {
              'A': {'total': 0, 'correct': 0},
              'B': {'total': 2, 'correct': 3}
            }
          },
          {'bySubject': 'invalid'},
        ]),
        isEmpty);
  });
}
