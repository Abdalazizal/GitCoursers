import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/sync_attempt_fence.dart';

void main() {
  test('a manual lease or opt-in change permanently invalidates older attempts',
      () {
    final fence = SyncAttemptFence(), old = fence.capture();
    expect(fence.matches(old), true);
    fence.invalidate();
    final next = fence.capture();
    expect(fence.matches(old), false);
    expect(fence.matches(next), true);
    fence.invalidate();
    expect(fence.matches(next), false);
  });
}
