import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/home/widgets/dashboard_settings_studio.dart';
import 'package:smart_horizons_academy/features/security/app_lock_screen.dart';
import 'package:smart_horizons_academy/features/settings/preferences_hub_screen.dart';

import 'support/widget_hive.dart';

void main() {
  WidgetHive.register();

  testWidgets('lists every stored preference and opens the owning screens',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dir = WidgetHive.tempDir('prefs_hub_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('prefs_hub'));
    }))!;
    final appearance = Appearance(store);
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: PreferencesHubScreen(store: store, appearance: appearance)));
    await tester.pumpAndSettle();
    for (final title in [
      'الدراسة والوقت',
      'المظهر والألوان',
      'المكونات والأزرار',
      'الإشعارات والتنبيهات',
      'قفل التطبيق',
      'الخصوصية والموافقات',
      'اللغة والدعم',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }

    // The component studio opens straight on its own tab.
    await tester.tap(find.text('المكونات والأزرار'));
    await tester.pumpAndSettle();
    expect(find.text('شكل الأزرار'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('الدراسة والوقت'));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardSettingsStudio), findsOneWidget);
    Navigator.of(tester.element(find.byType(DashboardSettingsStudio)))
        .pop(DashboardSettings.fromRecords(const [
      {'name': 'سارة'}
    ]));
    await settleStorage(tester);
    expect(
        DashboardSettings.fromRecords(store.readRecords(DashboardSettings.key))
            .name,
        'سارة');

    await tester.tap(find.text('قفل التطبيق'));
    // The real device check has no platform in tests, so the screen keeps
    // its progress indicator; advance time instead of waiting to settle.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AppLockScreen), findsOneWidget);
  });
}
