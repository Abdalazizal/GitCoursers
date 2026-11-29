import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_premium_menu.dart';
import 'package:smart_horizons_academy/app/widgets/academy_ui_kit.dart';

void main() {
  testWidgets(
      'consistent popup keeps the selected action identity and callback',
      (tester) async {
    String? selected;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      home: Scaffold(
          body: PopupMenuButton<String>(
        tooltip: 'إجراءات الموعد',
        onSelected: (value) => selected = value,
        itemBuilder: (_) => [
          AcademyPremiumMenu.action<String>(
              'edit', 'تحرير', Icons.edit_note_outlined),
          AcademyPremiumMenu.action<String>(
              'reschedule', 'إعادة الجدولة', Icons.event_repeat_rounded),
        ],
      )),
    ));
    await tester.tap(find.byTooltip('إجراءات الموعد'));
    await tester.pumpAndSettle();
    expect(find.text('إعادة الجدولة'), findsOneWidget);
    await tester.tap(find.text('إعادة الجدولة'));
    await tester.pumpAndSettle();
    expect(selected, 'reschedule');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'shared section header and status badge support narrow RTL screens',
      (tester) async {
    tester.view.physicalSize = const Size(390, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ar'),
      home: Scaffold(
          body: SafeArea(
              child: SingleChildScrollView(
        child: Column(children: [
          AcademySectionHeader(
              title: 'التقويم الأكاديمي والمواعيد المحفوظة',
              subtitle: 'إدارة المواعيد والإشعارات على الهاتف',
              icon: Icons.calendar_month_outlined),
          AcademyStatusBadge(label: 'قيد التنفيذ'),
        ]),
      ))),
    ));
    expect(find.text('قيد التنفيذ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide table remains scrollable on a narrow phone',
      (tester) async {
    tester.view.physicalSize = const Size(350, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
          body: AcademyTableViewport(
        minWidth: 720,
        child: SizedBox(
            width: 720,
            height: 100,
            child: Text('الحقول المؤسسية')), // Represent a wide table.
      )),
    ));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
