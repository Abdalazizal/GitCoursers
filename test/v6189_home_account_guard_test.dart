import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout_service.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

void main() {
  test('cloud-derived home settings reject a different active account',
      () async {
    final dir = await Directory.systemTemp.createTemp('shca_home_guard');
    Hive.init(dir.path);
    final box = await Hive.openBox<String>('home_guard');
    String? account = 'a';
    try {
      final store = LocalStore.fromBox(box, account: () => account);
      final persistence =
          LocalHomeSettingsPersistence(store, expectedAccount: 'a');
      account = 'b';
      await expectLater(
          persistence.compareAndSet([
            {'id': 'home_preferences'}
          ], expectedRaw: null),
          throwsStateError);
      expect(store.read(HomeHub.settingsKey), isNull);
      account = 'a';
      await persistence.compareAndSet([
        {'id': 'home_preferences'}
      ], expectedRaw: null);
      expect(store.readRecords(HomeHub.settingsKey).single['id'],
          'home_preferences');
    } finally {
      await box.deleteFromDisk();
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}
