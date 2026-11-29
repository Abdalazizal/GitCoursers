import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/recommendation_decision_log.dart';

void main() {
  test('decision history is bounded and survives normalization', () {
    var history = <Map<String, dynamic>>[];
    for (var i = 0; i < 270; i++) {
      history = RecommendationDecisionLog.append(history,
          action: 'dismissed',
          key: 'lesson:$i',
          at: DateTime.utc(2026, 11, 19),
          reason: 'student choice');
    }
    expect(history.length, 250);
    expect(history.last['key'], 'lesson:269');
    expect(RecommendationDecisionLog.normalize(history), history);
  });
}
