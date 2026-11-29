import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_duration.dart';

void main() {
  test('seconds take priority over legacy minutes', () {
    expect(
        AcademyDuration.seconds({'durationMinutes': 2, 'durationSeconds': 75}),
        75);
    expect(AcademyDuration.seconds({'durationMinutes': 2}), 120);
    expect(AcademyDuration.legacyMinutes(75), 2);
    expect(AcademyDuration.format(75), '1 د 15 ث');
  });
}
