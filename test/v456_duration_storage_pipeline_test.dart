import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/duration_migration.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  test('legacy records gain exact seconds and remain idempotent', () {
    final old = {'id': 'one', 'minutes': 3};
    final once =
        DurationMigration.normalizeForStorage('stage3_study_plan', [old]);
    expect(once.single['durationSeconds'], 180);
    expect(
        DurationMigration.normalizeForStorage('stage3_study_plan', once), once);
    expect(old.containsKey('durationSeconds'), false);
  });
  test('partial minute remains exact through normalized records', () {
    final rows =
        DurationMigration.normalizeForStorage('stage3_planner_sessions', [
      {'id': 'one', 'durationMinutes': 2, 'durationSeconds': 75}
    ]);
    expect(rows.single['durationSeconds'], 75);
    expect(rows.single['durationMinutes'], 2);
  });
  test('unrelated numeric fields are unchanged', () {
    final rows = DurationMigration.normalizeForStorage('other', [
      {'id': 'x', 'minutes': 7, 'timestamp': 123}
    ]);
    expect(rows.single['durationSeconds'], isNull);
    expect(rows.single['timestamp'], 123);
  });
  test('backup encoding retains exact duration', () {
    final json = WorkspaceBackupCodec.encode({
      'stage3_study_plan': [
        {'id': 'x', 'minutes': 2, 'durationSeconds': 61}
      ]
    });
    expect(json, contains('"durationSeconds":61'));
  });
}
