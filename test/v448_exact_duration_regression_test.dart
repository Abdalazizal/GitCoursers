import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/agenda_status.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';

void main() {
  test('one-second session expires exactly at second boundary', () {
    final start = DateTime.utc(2026, 11, 18, 12);
    final session = <String, dynamic>{
      'startsAt': start.toIso8601String(),
      'durationMinutes': 1,
      'durationSeconds': 1,
    };
    expect(AgendaStatus.at(session, start), 'now');
    expect(AgendaStatus.at(session, start.add(const Duration(seconds: 1))),
        'late');
  });
  test('legacy minutes still read as exact seconds', () {
    expect(
        StudyDuration.seconds({'durationMinutes': 3},
            minutesKey: 'durationMinutes'),
        180);
    expect(
        StudyDuration.seconds({'durationMinutes': 3, 'durationSeconds': 61},
            minutesKey: 'durationMinutes'),
        61);
  });
  test('precise dashboard settings survive serialization', () {
    const settings = DashboardSettings(
        name: '',
        mode: 'normal',
        dayBudgetSeconds: 91,
        focusSeconds: 17,
        breakSeconds: 3);
    final restored = DashboardSettings.fromRecords(settings.toRecords());
    expect(restored.exactDayBudgetSeconds, 91);
    expect(restored.exactFocusSeconds, 17);
    expect(restored.exactBreakSeconds, 3);
  });
}
