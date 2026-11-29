import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';

void main() {
  test('seconds remain visible and do not round up', () {
    expect(StudyDuration.label(1), '1 ثانية');
    expect(StudyDuration.label(75), '1 دقيقة و15 ثانية');
    expect(StudyDuration.label(3601), '1 ساعة و1 ثانية');
  });
  test('legacy minutes are supported', () {
    expect(StudyDuration.seconds({'minutes': 2}), 120);
    expect(StudyDuration.seconds({'minutes': 2, 'durationSeconds': 75}), 75);
  });
}
