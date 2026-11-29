import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout_service.dart';

class MemoryHomeSettings implements HomeSettingsPersistence {
  String? raw;
  @override
  String? readRaw() => raw;
  @override
  List<Map<String, dynamic>> readRecords() => raw == null
      ? []
      : (jsonDecode(raw!) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  @override
  Future<void> compareAndSet(List<Map<String, dynamic>> records,
      {required String? expectedRaw}) async {
    if (raw != expectedRaw) throw StateError('stale write');
    raw = jsonEncode(records);
  }
}

void main() {
  test('saved settings keep the historical Hive record key and schema',
      () async {
    final backend = MemoryHomeSettings();
    final service = HomeLayoutService.withStorage(backend);
    final saved = await service.save({
      ...service.read(),
      'layoutCards': ['summary', 'today'],
      'layoutProfiles': {
        'phone': {
          'layoutCards': ['today'],
          'layoutDensity': 'compact',
          'layoutColumns': 1,
          'layoutGap': 9
        },
      },
    }, expectedRaw: null);
    expect(saved['layoutCards'], ['summary', 'today']);
    expect(backend.readRecords().single['id'], 'home_preferences');
    expect(backend.readRecords().single['layoutSchemaVersion'], 2);
    expect(service.read()['layoutProfiles'], isNotEmpty);
    expect(HomeHub.settingsKey, 'home_hub_settings_v1');
  });

  test('stale concurrent settings edit cannot overwrite newer design',
      () async {
    final backend = MemoryHomeSettings();
    final service = HomeLayoutService.withStorage(backend);
    await service.save(service.read(), expectedRaw: null);
    final stale = backend.readRaw();
    await service
        .save({...service.read(), 'dailyGoalMinutes': 100}, expectedRaw: stale);
    final latest = backend.readRaw();
    await expectLater(
        service.save({...service.read(), 'dailyGoalMinutes': 150},
            expectedRaw: stale),
        throwsStateError);
    expect(backend.readRaw(), latest);
    expect(service.read()['dailyGoalMinutes'], 100);
  });

  test('future schema is left untouched on disk', () async {
    final backend = MemoryHomeSettings()
      ..raw = jsonEncode([
        {'id': 'home_preferences', 'layoutSchemaVersion': 999}
      ]);
    final before = backend.raw;
    final service = HomeLayoutService.withStorage(backend);
    expect(() => service.read(), throwsFormatException);
    await expectLater(
        service.save(HomeHub.normalizeSettings(null), expectedRaw: before),
        throwsFormatException);
    expect(backend.raw, before);
  });
}
