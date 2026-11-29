import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('selecting a preset changes the theme and survives reopen',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('v397_theme_');
    try {
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        return LocalStore.fromBox(
            await Hive.openBox<String>('appearance_v397'));
      }))!;
      final appearance = Appearance(store);
      await tester.runAsync(() => appearance.applyDesign('شفق تفاعلي'));
      expect(appearance.mode, ThemeMode.dark);
      expect(appearance.seed, 0xFF8875F7);
      expect(appearance.theme(Brightness.dark).colorScheme.primary,
          isNot(const Color(0xFF00A991)));
      final reopened = Appearance(store);
      expect(reopened.seed, appearance.seed);
      expect(reopened.accent, appearance.accent);
      expect(reopened.mode, ThemeMode.dark);
      appearance.dispose();
      reopened.dispose();
      await tester.runAsync(store.close);
    } finally {
      await closeHiveInWidgetTest(tester);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });
}
