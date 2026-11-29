import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/revision_poll_policy.dart';

void main() {
  test('bounded foreground backoff', () {
    expect(
        [0, 1, 2, 3, 4, 99, -1]
            .map((n) => RevisionPollPolicy.delay(n).inSeconds),
        [5, 10, 20, 40, 60, 60, 5]);
  });
}
