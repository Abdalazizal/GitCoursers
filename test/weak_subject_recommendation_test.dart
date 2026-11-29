import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/learning/assessment_insights.dart';

void main() {
  test(
      'weak subjects below 60% from self-reported history become assessment recommendations',
      () {
    final history = [
      {
        'bySubject': {
          'الرياضيات': {'total': 10, 'correct': 4},
          'الفيزياء': {'total': 10, 'correct': 9}
        }
      },
      {
        'bySubject': {
          'الرياضيات': {'total': 10, 'correct': 5}
        }
      },
    ];
    final subjects = AssessmentInsights.bySubject(history);
    final rows = HomeHub.recommendations(
      tasks: const [],
      nodes: const [],
      progress: const [],
      weakSubjects: subjects,
      now: DateTime(2026, 11, 16),
    );
    expect(rows.length, 1);
    expect(rows.single['type'], 'assessment');
    expect(rows.single['title'], 'الرياضيات');
    expect(rows.single['reason'], contains('45%'));
  });
}
