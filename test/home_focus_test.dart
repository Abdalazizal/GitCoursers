import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_focus.dart';

void main() {
  test('timer pause and finish count only elapsed foreground intervals', () {
    final t0 = DateTime.utc(2026, 11, 13, 10, 0, 0);
    final active = <String, dynamic>{
      'id': '1',
      'title': 'دراسة',
      'seconds': 7,
      'startedAt': t0.toIso8601String()
    };
    expect(HomeFocus.elapsed(active, t0.add(const Duration(seconds: 23))), 30);
    final paused =
        HomeFocus.paused(active, t0.add(const Duration(seconds: 23)));
    expect(paused['seconds'], 30);
    expect(paused['startedAt'], isNull);
    final saved = HomeFocus.finish(paused, t0.add(const Duration(hours: 1)));
    expect(saved['seconds'], 30, reason: 'time while paused does not accrue');
    expect(HomeFocus.validateHistory([saved]), isEmpty);
    expect(active['seconds'], 7, reason: 'source must remain unchanged');
  });
  test('rejects corrupt focus history and duplicate IDs', () {
    final row = {
      'id': 'x',
      'title': 'كتاب',
      'seconds': 35,
      'endedAt': '2026-11-13T10:30:00Z'
    };
    expect(
        HomeFocus.validateHistory([
          row,
          {...row}
        ]),
        isNotEmpty);
    expect(
        HomeFocus.validateHistory([
          {...row, 'seconds': -1}
        ]),
        isNotEmpty);
    expect(
        HomeFocus.validateActive([
          {'id': 'x', 'title': 'درس', 'seconds': 0, 'startedAt': null}
        ]),
        isEmpty);
    expect(
        HomeFocus.validateActive([
          {'id': 'x', 'title': 'درس', 'seconds': -1}
        ]),
        isNotEmpty);
  });
  test('weekly and daily actual study seconds use completion time', () {
    final history = [
      {
        'id': '1',
        'title': 'A',
        'seconds': 1200,
        'endedAt': '2026-11-13T10:00:00'
      },
      {
        'id': '2',
        'title': 'B',
        'seconds': 300,
        'endedAt': '2026-11-12T12:00:00'
      },
    ];
    final result = HomeFocus.overview(history, DateTime(2026, 11, 13, 15));
    expect(result['todaySeconds'], 1200);
    expect(result['weekSeconds'], 1500);
    expect(HomeFocus.weeklySeconds(history, DateTime(2026, 11, 13, 15)),
        [0, 0, 0, 300, 1200, 0, 0]);
  });
}
