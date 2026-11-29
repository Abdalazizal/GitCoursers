import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';

void main() {
  test('missing records give empty name and normal mode', () {
    final s = DashboardSettings.fromRecords(const []);
    expect(s.name, '');
    expect(s.mode, 'normal');
  });

  test('name is trimmed and an unknown mode falls back to normal', () {
    final s = DashboardSettings.fromRecords([
      {'name': '  سارة ', 'mode': 'exam'}
    ]);
    expect(s.name, 'سارة');
    expect(s.mode, 'exam');
    expect(
        DashboardSettings.fromRecords([
          {'mode': 'x'}
        ]).mode,
        'normal');
    expect(const DashboardSettings(name: 'أ', mode: 'morning').toRecords(), [
      {
        'name': 'أ',
        'mode': 'morning',
        'phonePreview': false,
        'weakThreshold': 60,
        'chartType': 'bars',
        'dayBudgetMinutes': 180,
        'maxTasksPerDay': 10,
        'focusMinutes': 25,
        'breakMinutes': 5,
        'dayBudgetSeconds': 10800,
        'focusSeconds': 1500,
        'breakSeconds': 300,
        'lockLayout': false,
        'showGoals': false,
        'studyStartHour': 8,
        'studyEndHour': 22
      }
    ]);
    expect(
        DashboardSettings.fromRecords([
          {'phonePreview': true}
        ]).phonePreview,
        isTrue);
  });

  test('layout lock is off by default and survives a save', () {
    expect(DashboardSettings.fromRecords(const []).lockLayout, isFalse);
    expect(
        DashboardSettings.fromRecords([
          {'lockLayout': true}
        ]).lockLayout,
        isTrue);
    expect(
        DashboardSettings.fromRecords([
          {'lockLayout': 'yes'}
        ]).lockLayout,
        isFalse);
    const locked =
        DashboardSettings(name: '', mode: 'normal', lockLayout: true);
    expect(
        DashboardSettings.fromRecords(locked.toRecords()).lockLayout, isTrue);
  });

  test('welcome line follows the mode and uses the name when present', () {
    expect(
        DashboardSettings.welcomeLine(
            name: 'سارة', mode: 'normal', todayCount: 0, weakCount: 0),
        'مرحباً، سارة. ابدأ من المستحقات أدناه.');
    expect(
        DashboardSettings.welcomeLine(
            name: '', mode: 'morning', todayCount: 2, weakCount: 0),
        'مرحباً بك. لديك 2 جلسة اليوم.');
    expect(
        DashboardSettings.welcomeLine(
            name: '', mode: 'exam', todayCount: 0, weakCount: 0),
        'مرحباً بك. لا توجد مواد ضعيفة مسجلة.');
    expect(
        DashboardSettings.welcomeLine(
            name: '', mode: 'exam', todayCount: 0, weakCount: 3),
        'مرحباً بك. مواد تحتاج مراجعة: 3.');
  });
}
