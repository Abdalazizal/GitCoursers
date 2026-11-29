import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_card.dart';
import 'package:smart_horizons_academy/app/widgets/academy_ui_kit.dart';
import 'package:smart_horizons_academy/app/widgets/academy_premium_menu.dart';

void main() {
  testWidgets('academy card inherits live theme without losing callbacks',
      (tester) async {
    var tapped = 0;
    final firstTheme = ThemeData(
        useMaterial3: true,
        cardTheme: const CardThemeData(color: Color(0xFFEAF4FF)));
    await tester.pumpWidget(MaterialApp(
      theme: firstTheme,
      home: Scaffold(
          body: AcademyCard(
        child:
            ListTile(title: const Text('مهمة دراسية'), onTap: () => tapped++),
      )),
    ));
    final card = tester.widget<Card>(find.byType(Card));
    expect(card.color, isNull);
    expect(Theme.of(tester.element(find.text('مهمة دراسية'))).cardTheme.color,
        const Color(0xFFEAF4FF));
    await tester.tap(find.text('مهمة دراسية'));
    expect(tapped, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact section header places actions below title',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    var pressed = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SafeArea(
              child: AcademySectionHeader(
        title: 'خطة اليوم الدراسية والمواعيد الأكاديمية',
        subtitle: 'أنشطة الدراسة ومتابعة المهام',
        icon: Icons.event_note,
        actions: [
          FilledButton(
              onPressed: () => pressed++, child: const Text('إضافة مهمة'))
        ],
      ))),
    ));
    final title =
        tester.getTopLeft(find.text('خطة اليوم الدراسية والمواعيد الأكاديمية'));
    final button = tester.getTopLeft(find.text('إضافة مهمة'));
    expect(button.dy, greaterThan(title.dy));
    await tester.tap(find.text('إضافة مهمة'));
    expect(pressed, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('popup actions keep actual selection after redesign',
      (tester) async {
    String? value;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: PopupMenuButton<String>(
        tooltip: 'إجراءات الدراسة',
        onSelected: (v) => value = v,
        itemBuilder: (_) => [
          AcademyPremiumMenu.action<String>(
              'today', 'خطة اليوم', Icons.today_outlined),
          AcademyPremiumMenu.action<String>(
              'calendar', 'التقويم الأكاديمي', Icons.calendar_month_outlined),
        ],
      )),
    ));
    await tester.tap(find.byTooltip('إجراءات الدراسة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('التقويم الأكاديمي'));
    await tester.pumpAndSettle();
    expect(value, 'calendar');
    expect(tester.takeException(), isNull);
  });

  testWidgets('table viewport supports narrow widths and wide content',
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
        minWidth: 720,
        child: SizedBox(width: 720, height: 80, child: Text('جدول البيانات')),
      )),
    ));
    expect(find.text('جدول البيانات'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
