import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/motion_prefs.dart';

void main() {
  test('defaults: short slide without stagger to keep navigation fluid', () {
    const d = MotionPrefs.defaults;
    expect(d.duration, const Duration(milliseconds: 150));
    expect(d.reverseDuration, const Duration(milliseconds: 110));
    expect(d.travel, 8);
    expect(d.style, MotionStyle.slide);
  });

  test('rich timing stays an explicit slower option, 280/190 ms', () {
    const r = MotionPrefs(rich: true);
    expect(r.duration, const Duration(milliseconds: 280));
    expect(r.reverseDuration, const Duration(milliseconds: 190));
    expect(r.travel, 24);
  });

  test('master switch off makes everything instant', () {
    const off = MotionPrefs(enabled: false, rich: true);
    expect(off.duration, Duration.zero);
    expect(off.reverseDuration, Duration.zero);
    expect(off.travel, 0);
    expect(off.staggerDelay(5), Duration.zero);
  });

  test('stagger: subtle is 20 ms per row, rich is 40 ms, capped at 12 steps',
      () {
    expect(const MotionPrefs().staggerDelay(0), Duration.zero);
    expect(const MotionPrefs(stagger: true).staggerDelay(3),
        const Duration(milliseconds: 60));
    expect(const MotionPrefs(rich: true, stagger: true).staggerDelay(3),
        const Duration(milliseconds: 120));
    // index 15 is capped to 12 steps: 12 * 40 = 480 ms
    expect(const MotionPrefs(rich: true, stagger: true).staggerDelay(15),
        const Duration(milliseconds: 480));
    expect(const MotionPrefs(stagger: false).staggerDelay(3), Duration.zero);
  });

  test('fromJson falls back for missing or invalid values', () {
    expect(MotionPrefs.fromJson(null), MotionPrefs.defaults);
    final p = MotionPrefs.fromJson(
        {'enabled': 'false', 'style': 'spin', 'rich': true});
    // "false" is not a real boolean, so enabled stays true; unknown style falls back to slide
    expect(p.enabled, isTrue);
    expect(p.style, MotionStyle.slide);
    expect(p.rich, isTrue);
    expect(p.stagger, isFalse);
  });

  test('toJson and fromJson round-trip valid settings', () {
    const value = MotionPrefs(
        enabled: true, rich: true, style: MotionStyle.scale, stagger: false);
    expect(MotionPrefs.fromJson(value.toJson()), value);
    expect(
        MotionPrefs.fromJson(
                const MotionPrefs(style: MotionStyle.fade).toJson())
            .style,
        MotionStyle.fade);
  });
}
