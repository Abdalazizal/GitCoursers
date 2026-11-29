import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/media_viewing_history.dart';

int credit({
  int before = 0,
  required int after,
  int elapsed = 1000,
  double speed = 1,
  bool playing = true,
}) =>
    MediaViewingHistory.eligibleWatchedMs(
      beforePositionMs: before,
      afterPositionMs: after,
      elapsedMs: elapsed,
      speed: speed,
      continuouslyPlaying: playing,
    );

void main() {
  test('a clock gap of exactly 10 seconds is counted, 10001 ms is not', () {
    expect(credit(after: 10000, elapsed: 10000), 10000);
    expect(credit(after: 10001, elapsed: 10001), 0);
  });

  test('speeds 0.5 and 2 are accepted; anything outside them earns nothing',
      () {
    expect(credit(after: 500, speed: 0.5), 1000);
    expect(credit(after: 2000, speed: 2), 1000);
    expect(credit(after: 500, speed: 0.49), 0);
    expect(credit(after: 2000, speed: 2.01), 0);
  });

  test('a non-finite speed earns nothing', () {
    expect(credit(after: 1000, speed: double.nan), 0);
    expect(credit(after: 1000, speed: double.infinity), 0);
  });

  test('the movement allowance is elapsed x speed plus 400 ms, inclusive', () {
    // At speed 2 over 1000 ms the allowance is 2400 ms.
    expect(credit(after: 2400, speed: 2), 1000);
    expect(credit(after: 2401, speed: 2), 0);
    // At speed 1 over 1000 ms the allowance is 1400 ms.
    expect(credit(after: 1400), 1000);
    expect(credit(after: 1401), 0);
  });

  test('credit is scaled by speed and never exceeds the elapsed time', () {
    // 1400 ms of movement at speed 2 is 700 ms of real time.
    expect(credit(after: 1400, speed: 2), 700);
    // 500 ms of movement at speed 0.5 is 1000 ms of real time, capped at 1000.
    expect(credit(after: 500, speed: 0.5), 1000);
  });

  test(
      'no movement, backward movement, a pause or zero elapsed time earns nothing',
      () {
    expect(credit(before: 500, after: 500), 0);
    expect(credit(before: 500, after: 100), 0);
    expect(credit(after: 1000, playing: false), 0);
    expect(credit(after: 1000, elapsed: 0), 0);
  });
}
