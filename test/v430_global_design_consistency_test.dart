import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';

void main() {
  testWidgets('اختيار جديد يحفظ القيمة ويستخدم تصميم الحقول الموحد',
      (tester) async {
    String current = 'local';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
      builder: (context, update) => AcademySelectField<String>(
        label: 'قرار حل التعارض',
        value: current,
        options: const {'local': 'الاحتفاظ بالمحلي', 'cloud': 'اختيار السحابي'},
        onChanged: (next) => update(() => current = next ?? current),
      ),
    ))));
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختيار السحابي').last);
    await tester.pumpAndSettle();
    expect(current, 'cloud');
    expect(tester.takeException(), isNull);
  });

  testWidgets('القيم المفقودة لا تسبب انهيار القائمة', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: AcademySelectField<int>(
          label: 'أوزان التوصية',
          value: 999,
          options: const {50: '50%', 100: '100%'},
          onChanged: (_) {}),
    )));
    expect(tester.takeException(), isNull);
    expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
  });

  testWidgets('إيقاف القائمة يمنع تغيير القيمة', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: AcademySelectField<String>(
          label: 'حالة العرض',
          value: 'a',
          options: const {'a': 'نشط', 'b': 'متوقف'},
          enabled: false,
          onChanged: (_) => fail('يجب ألا يتغير الحقل المعطل')),
    )));
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
