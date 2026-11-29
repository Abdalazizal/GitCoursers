import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';
import 'package:smart_horizons_academy/features/home/widgets/dashboard_settings_studio.dart';

void main() {
  testWidgets('daily budget can be entered directly and saved', (tester) async {
    tester.view.physicalSize = const Size(1250, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    DashboardSettings? saved;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: Center(
                    child: FilledButton(
                        onPressed: () async => saved =
                            await Navigator.of(context).push<DashboardSettings>(
                                MaterialPageRoute(
                                    builder: (_) =>
                                        const DashboardSettingsStudio(
                                            initial: DashboardSettings(
                                                name: '', mode: 'normal')))),
                        child: const Text('فتح الإعدادات')))))));
    await tester.tap(find.text('فتح الإعدادات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ميزانية اليوم'));
    await tester.pumpAndSettle();
    // The budget is edited in exact seconds since the V4.45 migration.
    await tester.enterText(
        find.byKey(const ValueKey('settings_dayBudgetSeconds')), '14100');
    await tester.tap(find.text('حفظ وتطبيق'));
    await tester.pumpAndSettle();
    expect(saved?.exactDayBudgetSeconds, 14100);
    expect(saved?.toRecords().single['dayBudgetMinutes'], 235);
  });

  testWidgets('saving refuses an invalid budget', (tester) async {
    tester.view.physicalSize = const Size(1250, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
        home: DashboardSettingsStudio(
            initial: DashboardSettings(name: '', mode: 'normal'))));
    await tester.tap(find.text('ميزانية اليوم'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('settings_dayBudgetSeconds')), '99999');
    await tester.tap(find.text('حفظ وتطبيق'));
    await tester.pumpAndSettle();
    expect(find.textContaining('أدخل قيمة صحيحة'), findsOneWidget);
  });
}
