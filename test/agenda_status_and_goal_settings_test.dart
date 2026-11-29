import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';
import 'package:smart_horizons_academy/core/learning/agenda_status.dart';

void main() {
  test('session state follows its planned window', () {
    final session = {'startsAt': '2026-11-16T10:00:00Z', 'durationMinutes': 30};
    expect(AgendaStatus.at(session, DateTime.utc(2026, 11, 16, 9)), 'upcoming');
    expect(AgendaStatus.at(session, DateTime.utc(2026, 11, 16, 10, 10)), 'now');
    expect(
        AgendaStatus.at(session, DateTime.utc(2026, 11, 16, 10, 30)), 'late');
  });

  test('a session with no usable start time is treated as upcoming, not late',
      () {
    expect(
        AgendaStatus.at({'startsAt': 'bad', 'durationMinutes': 30},
            DateTime.utc(2026, 11, 16, 12)),
        'upcoming');
  });

  test('goals are hidden by default and survive a save', () {
    expect(DashboardSettings.fromRecords(const []).showGoals, isFalse);
    expect(
        DashboardSettings.fromRecords([
          {'showGoals': true}
        ]).showGoals,
        isTrue);
    const shown = DashboardSettings(name: '', mode: 'normal', showGoals: true);
    expect(DashboardSettings.fromRecords(shown.toRecords()).showGoals, isTrue);
  });
}
