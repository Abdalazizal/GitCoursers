import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_focus.dart';

void main() {
  test('target focus time is validated and preserved on completion', () {
    final start = DateTime.utc(2026, 11, 13, 15, 0);
    final active = <String, dynamic>{
      'id': 'focus_a',
      'title': 'رياضيات',
      'seconds': 0,
      'targetMinutes': 25,
      'taskId': '',
      'startedAt': start.toIso8601String(),
    };
    expect(HomeFocus.validateActive([active]), isEmpty);
    final finished =
        HomeFocus.finish(active, start.add(const Duration(minutes: 18)));
    expect(finished['seconds'], 1080);
    expect(finished['targetMinutes'], 25);
    expect(HomeFocus.validateHistory([finished]), isEmpty);
    expect(
        HomeFocus.validateActive([
          {...active, 'targetMinutes': 481}
        ]),
        isNotEmpty);
  });
}
