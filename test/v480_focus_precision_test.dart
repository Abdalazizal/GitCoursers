import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_focus.dart';

void main() {
  test('exact focus target seconds and legacy minute compatibility', () {
    expect(HomeFocus.targetSeconds({'targetSeconds': 125, 'targetMinutes': 3}),
        125);
    expect(HomeFocus.targetSeconds({'targetMinutes': 25}), 1500);
    expect(HomeFocus.targetSeconds({}), isNull);
  });

  test('rejects invalid target seconds without changing legacy storage', () {
    final row = <String, dynamic>{
      'id': 'focus-1',
      'title': 'قراءة',
      'seconds': 0,
      'startedAt': null,
      'targetMinutes': 2,
      'targetSeconds': 28801,
    };
    expect(HomeFocus.validateActive([row]), isNotEmpty);
    expect(
        HomeFocus.validateActive([
          {...row, 'targetSeconds': 125}
        ]),
        isEmpty);
  });

  test('completed record retains exact target', () {
    final now = DateTime.utc(2026, 11, 18, 10);
    final row = <String, dynamic>{
      'id': 'focus-1',
      'title': 'قراءة',
      'taskId': '',
      'seconds': 125,
      'startedAt': null,
      'targetMinutes': 3,
      'targetSeconds': 125,
    };
    final finished = HomeFocus.finish(row, now);
    expect(finished['targetSeconds'], 125);
    expect(finished['seconds'], 125);
  });
}
