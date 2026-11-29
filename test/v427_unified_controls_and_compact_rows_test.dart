import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_surfaces.dart';

void main() {
  testWidgets('قائمة الأكاديمية تستجيب للتغيير وتعرض القيمة', (tester) async {
    var value = 'today';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: StatefulBuilder(
          builder: (context, refresh) => AcademySelectField<String>(
                label: 'طريقة العرض',
                value: value,
                options: const {'today': 'اليوم', 'week': 'الأسبوع'},
                onChanged: (next) => refresh(() => value = next ?? value),
              )),
    )));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الأسبوع').last);
    await tester.pumpAndSettle();
    expect(value, 'week');
    expect(tester.takeException(), isNull);
  });

  testWidgets('صفوف الإجراءات تتكيف مع العرض الضيق', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 650));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: Center(
      child: SizedBox(
          width: 290,
          child: HorizonListRow(
            leading: Icon(Icons.school_outlined),
            title: Text('عنوان قسم طويل'),
            subtitle: Text('شرح سجل الطالب'),
            trailing: SizedBox(
                width: 175,
                child: TextField(
                    decoration:
                        InputDecoration(labelText: 'اختر حالة التقدم'))),
          )),
    ))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('اختر حالة التقدم'), findsOneWidget);
  });
}
