import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_focus.dart';

void main() {
  test(
      'foreground checkpoint is durable and recovery does not add hours offline',
      () {
    final t0 = DateTime.utc(2026, 11, 13, 12);
    final running = <String, dynamic>{
      'id': 'focus1',
      'title': 'تجربة',
      'seconds': 12,
      'startedAt': t0.toIso8601String()
    };
    final checkpoint =
        HomeFocus.checkpoint(running, t0.add(const Duration(seconds: 15)));
    expect(checkpoint['seconds'], 27);
    expect(checkpoint['startedAt'], isNotNull);
    final recovered = HomeFocus.recover(checkpoint);
    expect(HomeFocus.elapsed(recovered, t0.add(const Duration(days: 1))), 27);
    expect(recovered['startedAt'], isNull);
    expect(running['seconds'], 12);
    expect(HomeFocus.validateActive([recovered]), isEmpty);
  });
}
