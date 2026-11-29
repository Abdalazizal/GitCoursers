import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_urgency.dart';

void main() {
  Map<String, dynamic> task(String id, String date, {bool done = false}) =>
      {'id': id, 'date': date, 'done': done};

  test('digest disappears when last overdue task is completed', () {
    final now = DateTime(2026, 11, 19, 14, 0);
    final late = task('late', '2026-11-18');
    expect(HomeUrgency.digestTime([late], now, hour: 16, minute: 37),
        DateTime(2026, 11, 19, 16, 37));
    late['done'] = true;
    expect(HomeUrgency.digestTime([late], now, hour: 16, minute: 37), isNull);
  });

  test('digest honors chosen minute and rolls to next local calendar day', () {
    final late = task('late', '2026-11-18');
    expect(
        HomeUrgency.digestTime([late], DateTime(2026, 11, 19, 16, 38),
            hour: 16, minute: 37),
        DateTime(2026, 11, 20, 16, 37));
  });

  test('invalid clock time is rejected without modifying tasks', () {
    final late = task('late', '2026-11-18');
    expect(
        () => HomeUrgency.digestTime([late], DateTime(2026, 11, 19), hour: 24),
        throwsFormatException);
    expect(late['date'], '2026-11-18');
  });
}
