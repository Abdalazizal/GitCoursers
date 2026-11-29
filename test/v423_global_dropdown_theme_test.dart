import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('old and new dropdowns inherit same academy color scheme',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('v423_menu_theme_');
    try {
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        return LocalStore.fromBox(await Hive.openBox<String>('v423_theme'));
      }))!;
      final appearance = Appearance(store);
      final light = appearance.theme(Brightness.light);
      expect(light.canvasColor, light.colorScheme.surface);
      expect(light.popupMenuTheme.color, light.colorScheme.surface);
      expect(light.dropdownMenuTheme.menuStyle?.backgroundColor?.resolve({}),
          light.colorScheme.surface);
      final dark = appearance.theme(Brightness.dark);
      expect(dark.canvasColor, dark.colorScheme.surface);

      String selected = 'today';
      await tester.pumpWidget(MaterialApp(
          theme: light,
          home: Scaffold(
              body: Center(
                  child: SizedBox(
                      width: 350,
                      child: AcademySelectField<String>(
                        label: 'طريقة العرض',
                        value: selected,
                        options: const {'today': 'اليوم', 'week': 'الأسبوع'},
                        onChanged: (value) {
                          if (value != null) selected = value;
                        },
                      ))))));
      expect(find.text('طريقة العرض'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الأسبوع').last);
      await tester.pumpAndSettle();
      expect(selected, 'week');
      expect(tester.takeException(), isNull);
      appearance.dispose();
      await tester.runAsync(store.close);
    } finally {
      await closeHiveInWidgetTest(tester);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });
}
