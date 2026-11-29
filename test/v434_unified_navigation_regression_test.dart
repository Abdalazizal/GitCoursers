import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_ui_kit.dart';
import 'package:smart_horizons_academy/app/widgets/academy_premium_menu.dart';
import 'package:smart_horizons_academy/features/home/widgets/premium_task_dialog.dart';

void main() {
  testWidgets('wide academy tables expose an independent horizontal scrollbar',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: AcademyTableViewport(
                minWidth: 800,
                child: SizedBox(
                    width: 800, height: 75, child: Text('جدول الدراسة'))))));
    expect(find.byType(Scrollbar), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu actions remain selectable with enlarged Arabic text',
      (tester) async {
    String? selected;
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
                body: PopupMenuButton<String>(
              constraints: const BoxConstraints(
                  minWidth: 210, maxWidth: 350, maxHeight: 430),
              position: PopupMenuPosition.under,
              onSelected: (id) => selected = id,
              itemBuilder: (_) => [
                AcademyPremiumMenu.action<String>('calendar',
                    'التقويم الأكاديمي وإدارة المواعيد', Icons.event,
                    description: 'انتقل إلى المواعيد المسجلة والتذكيرات')
              ],
            )))));
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('التقويم الأكاديمي وإدارة المواعيد'));
    await tester.pumpAndSettle();
    expect(selected, 'calendar');
    expect(tester.takeException(), isNull);
  });

  testWidgets('new task editor remains usable in a compact viewport',
      (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child: FilledButton(
                    onPressed: () => showDialog<PremiumTaskDraft>(
                        context: tester.element(find.byType(FilledButton)),
                        builder: (_) => PremiumTaskDialog(
                            initialDate: DateTime(2026, 11, 18))),
                    child: const Text('إضافة'))))));
    await tester.tap(find.text('إضافة'));
    await tester.pumpAndSettle();
    expect(find.text('مهمة دراسية جديدة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
