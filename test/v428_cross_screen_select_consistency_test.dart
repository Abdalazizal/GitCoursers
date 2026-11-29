import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';

void main() {
  testWidgets('اختيار النموذج يتغير ويحفظ القيمة على العرض الضيق',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String selected = 'الكل';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: SafeArea(
          child: Padding(
        padding: const EdgeInsets.all(12),
        child: StatefulBuilder(
            builder: (_, update) => AcademySelectField<String>(
                  label: 'حالة العمل',
                  value: selected,
                  options: const {
                    'الكل': 'الكل',
                    'مكتمل': 'مكتمل',
                    'قيد التنفيذ': 'قيد التنفيذ'
                  },
                  onChanged: (value) {
                    if (value != null) update(() => selected = value);
                  },
                )),
      )),
    )));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مكتمل').last);
    await tester.pumpAndSettle();
    expect(selected, 'مكتمل');
    expect(tester.takeException(), isNull);
  });

  testWidgets('الخيار المحذوف لا يعطل شاشة المعاينة', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: AcademySelectField<String>(
        label: 'المصدر',
        value: 'قديم',
        options: const {'الكل': 'الكل', 'جديد': 'جديد'},
        onChanged: (_) {},
      ),
    )));
    expect(tester.takeException(), isNull);
    expect(find.text('المصدر'), findsOneWidget);
  });
}
