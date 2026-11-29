import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/duration_storage_upgrade.dart';

void main() {
  late Directory temp;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('duration-upgrade-');
    Hive.init(temp.path);
  });
  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  test('migrates multiple collections durably and preserves exact seconds',
      () async {
    final box = await Hive.openBox<String>('upgrade');
    await box.put(
        'stage3_study_plan',
        jsonEncode([
          {'id': 'a', 'minutes': 3}
        ]));
    await box.put(
        'stage3_planner_sessions',
        jsonEncode([
          {'id': 'b', 'durationMinutes': 2, 'durationSeconds': 75}
        ]));
    await box.put(
        'stage3_planner_settings',
        jsonEncode([
          {'id': 'settings', 'focusMinutes': 25, 'breakSeconds': 95}
        ]));
    await DurationStorageUpgrade.run(box);
    expect(
        (jsonDecode(box.get('stage3_study_plan')!) as List)
            .single['durationSeconds'],
        180);
    expect(
        (jsonDecode(box.get('stage3_planner_sessions')!) as List)
            .single['durationSeconds'],
        75);
    final settings =
        (jsonDecode(box.get('stage3_planner_settings')!) as List).single;
    expect(settings['focusSeconds'], 1500);
    expect(settings['breakSeconds'], 95);
    expect(settings['breakMinutes'], 2);
    expect(box.get(DurationStorageUpgrade.marker), 'true');
    expect(box.get(DurationStorageUpgrade.journal), isNull);
    final stable = box.get('stage3_planner_sessions');
    await DurationStorageUpgrade.run(box);
    expect(box.get('stage3_planner_sessions'), stable);
  });

  test('restores interrupted upgrade from journal before reapplying', () async {
    final box = await Hive.openBox<String>('upgrade');
    const original = '[{"id":"a","minutes":1}]';
    await box.put(
        'stage3_study_plan', '[{"id":"a","durationSeconds":999,"minutes":17}]');
    await box.put(DurationStorageUpgrade.journal,
        jsonEncode({'stage3_study_plan': original}));
    await DurationStorageUpgrade.run(box);
    final row = (jsonDecode(box.get('stage3_study_plan')!) as List).single;
    expect(row['durationSeconds'], 60);
    expect(box.get(DurationStorageUpgrade.journal), isNull);
  });

  test('invalid records abort before modifying any collection', () async {
    final box = await Hive.openBox<String>('upgrade');
    const original = '[{"id":"a","minutes":2}]';
    await box.put('stage3_study_plan', original);
    await box.put('stage3_planner_sessions', '{"bad":"shape"}');
    await expectLater(DurationStorageUpgrade.run(box), throwsFormatException);
    expect(box.get('stage3_study_plan'), original);
    expect(box.get(DurationStorageUpgrade.marker), isNull);
  });
}
