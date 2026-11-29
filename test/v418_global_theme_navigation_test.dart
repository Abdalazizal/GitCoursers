import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('changing design updates full theme and navigation colors',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('v418_styles_');
    try {
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        return LocalStore.fromBox(await Hive.openBox<String>('v418_theme'));
      }))!;
      final appearance = Appearance(store);
      await tester.runAsync(
          () => appearance.applyDesign('المرجع الأزرق الملكي الداكن'));
      expect(appearance.mode, ThemeMode.dark);
      expect(appearance.navigationColor, isNotNull);
      expect(appearance.headerColor, isNotNull);
      final initialNavColor = appearance.navigationColor;
      await tester.runAsync(() => appearance.applyDesign('أفق أزرق سماوي'));
      expect(appearance.mode, ThemeMode.light);
      expect(appearance.navigationColor, isNot(initialNavColor));
      expect(appearance.theme(Brightness.light).scaffoldBackgroundColor,
          const Color(0xFFF1F6FF));
      await tester.runAsync(() => appearance.updateNavigationStyle('minimal'));
      expect(appearance.navigationStyle, 'minimal');
      final reopened = Appearance(store);
      expect(reopened.navigationStyle, 'minimal');
      expect(reopened.seed, appearance.seed);
      await tester.runAsync(() => appearance.saveNamedTheme('تصميمي'));
      await tester
          .runAsync(() => appearance.applyDesign('مرجع الإدارة المؤسسية'));
      await tester.runAsync(() => appearance.applyNamedTheme('تصميمي'));
      expect(appearance.navigationStyle, 'minimal');
      expect(appearance.seed, reopened.seed);
      appearance.dispose();
      reopened.dispose();
      await tester.runAsync(store.close);
    } finally {
      await closeHiveInWidgetTest(tester);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });
}
