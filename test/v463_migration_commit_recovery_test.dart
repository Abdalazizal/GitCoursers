import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/duration_storage_upgrade.dart';
import 'package:smart_horizons_academy/core/learning/duration_migration.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('v463-');
    Hive.init(directory.path);
  });
  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('home settings are migrated durably, preserving the exact goal',
      () async {
    final box = await Hive.openBox<String>('home');
    await box.put(
        'home_hub_settings_v1',
        jsonEncode([
          {
            'id': 'settings',
            'dailyGoalMinutes': 35,
            'layoutDensity': 'comfortable'
          }
        ]));
    await DurationStorageUpgrade.run(box);
    final record =
        (jsonDecode(box.get('home_hub_settings_v1')!) as List).single;
    expect(record['dailyGoalSeconds'], 2100);
    expect(record['layoutDensity'], 'comfortable');
    expect(box.get(DurationStorageUpgrade.marker), 'true');
  });

  test('committed journal is cleaned without reverting committed data',
      () async {
    final box = await Hive.openBox<String>('committed');
    const committed = '[{"id":"a","minutes":2,"durationSeconds":61}]';
    await box.put('stage3_study_plan', committed);
    await box.put(DurationStorageUpgrade.marker, 'true');
    await box.put(DurationStorageUpgrade.journal,
        jsonEncode({'stage3_study_plan': '[{"id":"a","minutes":1}]'}));
    await DurationStorageUpgrade.run(box);
    expect(box.get('stage3_study_plan'), committed);
    expect(box.get(DurationStorageUpgrade.journal), isNull);
  });

  test('old committed migration journal does not roll back user changes',
      () async {
    final box = await Hive.openBox<String>('previous');
    const current = '[{"id":"a","minutes":4,"durationSeconds":240}]';
    await box.put('stage3_study_plan', current);
    await box.put('__duration_upgrade_v462_complete', 'true');
    await box.put('__duration_upgrade_v462_journal',
        jsonEncode({'stage3_study_plan': '[{"id":"a","minutes":1}]'}));
    await DurationStorageUpgrade.run(box);
    expect(box.get('stage3_study_plan'), current);
    expect(box.get('__duration_upgrade_v462_journal'), isNull);
  });

  test('old unfinished migration restores and then reapplies conversion',
      () async {
    final box = await Hive.openBox<String>('unfinished');
    await box.put('stage3_study_plan', '[{"id":"a","minutes":99}]');
    await box.put('__duration_upgrade_v462_journal',
        jsonEncode({'stage3_study_plan': '[{"id":"a","minutes":3}]'}));
    await DurationStorageUpgrade.run(box);
    final row = (jsonDecode(box.get('stage3_study_plan')!) as List).single;
    expect(row['durationSeconds'], 180);
  });

  test('invalid negative legacy minutes are rejected rather than hidden', () {
    expect(
        () => DurationMigration.migrateRecord(
            'stage3_study_plan', {'id': 'a', 'minutes': -5}),
        throwsFormatException);
    expect(
        DurationMigration.migrateRecord('academy_curriculum_nodes_v1',
            {'id': 'untimed', 'durationMinutes': 0})['durationSeconds'],
        isNull);
  });
}
