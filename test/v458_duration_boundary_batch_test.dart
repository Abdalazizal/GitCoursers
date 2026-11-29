import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/academy/academy_csv_import.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';
import 'package:smart_horizons_academy/core/learning/duration_migration.dart';
import 'package:smart_horizons_academy/core/storage/duration_storage_upgrade.dart';

void main() {
  test('CSV exact seconds override stale compatibility minutes', () {
    final result = AcademyCsvImport.toNodes(
        'id,type,title,durationMinutes,durationSeconds\n'
        'lesson-1,lesson,Test,9999,75\n');
    expect(result.nodes, hasLength(1));
    expect(result.nodes.single['durationSeconds'], 75);
    expect(result.nodes.single['durationMinutes'], 2);
  });

  test('CSV rejects invalid seconds even if legacy minutes are valid', () {
    final result = AcademyCsvImport.toNodes(
        'id,type,title,durationMinutes,durationSeconds\n'
        'lesson-1,lesson,Test,2,0\n');
    expect(result.nodes, isEmpty);
    expect(result.warnings, isNotEmpty);
  });

  test('planner rejects sessions exceeding eight hours', () {
    final row = <String, dynamic>{
      'id': 'session',
      'title': 'Test',
      'startsAt': '2026-11-18T10:00:00',
      'priority': 'normal',
      'durationMinutes': 481,
    };
    expect(StudyPlanner.validSession(row), isFalse);
    row['durationMinutes'] = 2;
    row['durationSeconds'] = 75;
    expect(StudyPlanner.validSession(row), isTrue);
  });

  test('migration is idempotent and preserves fractional minutes as seconds',
      () {
    final first = DurationMigration.migrateRecord('stage3_planner_sessions',
        {'id': 's', 'durationMinutes': 3, 'durationSeconds': 121});
    expect(first['durationMinutes'], 3);
    expect(first['durationSeconds'], 121);
    expect(DurationMigration.migrateRecord('stage3_planner_sessions', first),
        first);
  });

  test('recovers interrupted previous-version journal before upgrading',
      () async {
    final directory = await Directory.systemTemp.createTemp('duration458');
    Hive.init(directory.path);
    try {
      final box = await Hive.openBox<String>('upgrade458');
      await box.put('stage3_study_plan', '[{"id":"s","minutes":90}]');
      await box.put(
          '__duration_upgrade_v457_journal',
          jsonEncode({
            'stage3_study_plan': '[{"id":"s","minutes":2}]',
          }));
      await DurationStorageUpgrade.run(box);
      final rows = jsonDecode(box.get('stage3_study_plan')!) as List;
      expect(rows.single['durationSeconds'], 120);
      expect(box.get('__duration_upgrade_v457_journal'), isNull);
      expect(box.get(DurationStorageUpgrade.marker), 'true');
    } finally {
      await Hive.close();
      await directory.delete(recursive: true);
    }
  });
}
