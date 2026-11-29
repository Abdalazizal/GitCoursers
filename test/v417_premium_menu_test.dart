import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_premium_menu.dart';

void main() {
  testWidgets('academy menu presents descriptive actions in Arabic',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      home: Scaffold(
        appBar: AppBar(actions: [
          PopupMenuButton<String>(
            key: const ValueKey('academy-menu'),
            position: PopupMenuPosition.under,
            constraints: const BoxConstraints(
                maxWidth: AcademyPremiumMenu.width, maxHeight: 410),
            itemBuilder: (_) => [
              AcademyPremiumMenu.section<String>(
                  'التنقل السريع', Icons.bolt_rounded),
              AcademyPremiumMenu.action<String>(
                  'today', 'يومي الدراسي الذكي', Icons.today_outlined,
                  description: 'خطة اليوم وأنشطة الدراسة'),
              AcademyPremiumMenu.action<String>(
                  'goals', 'الأهداف التعليمية', Icons.flag_outlined),
            ],
          )
        ]),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('academy-menu')));
    await tester.pumpAndSettle();
    expect(find.text('التنقل السريع'), findsOneWidget);
    expect(find.text('خطة اليوم وأنشطة الدراسة'), findsOneWidget);
    expect(find.text('الأهداف التعليمية'), findsOneWidget);
    await tester.tap(find.text('يومي الدراسي الذكي'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
