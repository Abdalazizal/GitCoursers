import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';

void main() {
  testWidgets('المكون المشترك يحفظ قيمة اختيار المستخدم', (tester) async {
    String? chosen = 'today';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: StatefulBuilder(
          builder: (context, update) => AcademySelectField<String>(
                label: 'الصفحة الافتراضية',
                value: chosen,
                options: const {'today': 'اليوم', 'week': 'الأسبوع'},
                onChanged: (value) => update(() => chosen = value),
              )),
    )));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الأسبوع').last);
    await tester.pumpAndSettle();
    expect(chosen, 'week');
  });

  testWidgets('القيمة المفقودة لا تسبب انهياراً للقائمة', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AcademySelectField<int>(
      label: 'إصدار',
      value: 77,
      options: const {1: 'الإصدار 1'},
      onChanged: (_) {},
    ))));
    expect(tester.takeException(), isNull);
    expect(find.text('إصدار'), findsOneWidget);
  });
}
