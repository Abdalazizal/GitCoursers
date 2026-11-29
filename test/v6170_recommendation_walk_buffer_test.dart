import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_recommendation_walk_buffer.dart';

void main() {
  Map<String, dynamic> row(String id, int returned, int remaining) => {
        'courseId': 'c1',
        'cohortId': 'co1',
        'lessonId': id,
        'returned': returned,
        'remaining': remaining
      };
  test('buffer ranks current session and deduplicates lesson contexts', () {
    final b = AcademyRecommendationWalkBuffer();
    b.addAll([row('a', 0, 5), row('b', 1, 1), row('a', 2, 0)]);
    expect(b.ranked.map((r) => r['lessonId']).toList(), ['a', 'b']);
    expect(b.ranked.length, 2);
  });
  test('buffer has a bounded memory and clear resets state', () {
    final b = AcademyRecommendationWalkBuffer();
    b.addAll(List.generate(101, (i) => row('l$i', 0, 1)));
    expect(b.ranked.length, 100);
    expect(b.truncated, true);
    b.clear();
    expect(b.ranked, isEmpty);
    expect(b.truncated, false);
  });
}
