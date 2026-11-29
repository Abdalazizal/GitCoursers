import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_filter_menu.dart';
import 'package:smart_horizons_academy/app/widgets/academy_action_toolbar.dart';

void main() {
  testWidgets('القائمة المشتركة تفتح وتختار وتعرض الحالة الحالية',
      (tester) async {
    var selected = 'all';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
      builder: (context, change) => AcademyFilterMenu<String>(
          tooltip: 'تصفية الأنشطة',
          value: selected,
          options: const {'all': 'كل الأنشطة', 'study': 'جلسة دراسة'},
          onSelected: (next) => change(() => selected = next)),
    ))));
    await tester.tap(find.byType(AcademyFilterMenu<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('جلسة دراسة').last);
    await tester.pumpAndSettle();
    expect(selected, 'study');
    expect(tester.takeException(), isNull);
  });

  testWidgets('شريط الإجراءات يلتف دون تجاوز العرض على الهاتف', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AcademyActionToolbar(
      children: [
        for (var i = 0; i < 8; i++)
          OutlinedButton(onPressed: () {}, child: Text('إجراء $i'))
      ],
    ))));
    expect(tester.takeException(), isNull);
    expect(find.byType(Wrap), findsWidgets);
  });
}
